package net.usekago.app.plugins

import net.usekago.app.ServiceController
import net.usekago.app.ServiceState
import net.usekago.app.common.Components
import net.usekago.app.common.GlobalState
import net.usekago.app.core.Core
import net.usekago.app.models.SharedState
import net.usekago.app.service.NetworkObserver
import com.google.gson.Gson
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

class ServicePlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var messenger: BinaryMessenger
    private lateinit var channel: MethodChannel
    private lateinit var coreChannel: MethodChannel
    private lateinit var scope: CoroutineScope
    private val gson = Gson()
    private var commandRevision = 0
    private var demandWatch: Job? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
        // The main thread is also Flutter's UI thread, where the first Core call would load it.
        scope.launch {
            runCatching { Core.load() }
                .onFailure { error -> GlobalState.log("Unable to load the Core: $error") }
        }
        messenger = binding.binaryMessenger
        channel = MethodChannel(messenger, SERVICE_CHANNEL)
        channel.setMethodCallHandler(this)
        // Serial: watchRoute keeps the latest intent by the order calls reach the Core.
        coreChannel = MethodChannel(
            messenger,
            CORE_CHANNEL,
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        )
        coreChannel.setMethodCallHandler(::onCoreMethodCall)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        coreChannel.setMethodCallHandler(null)
        scope.cancel()
        ServiceController.setEventListener(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "init" -> initialize(result)
            "shutdown" -> shutdown(result)
            "getRunTime" -> getRunTime(result)
            "syncState" -> syncState(call, result)
            "start" -> start(call, result)
            "stop" -> stop(call, result)
            "restart" -> restart(call, result)
            else -> result.notImplemented()
        }
    }

    private fun onCoreMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "invokeMethod" -> invokeMethod(call, result)
            else -> result.notImplemented()
        }
    }

    private fun initialize(result: MethodChannel.Result) {
        // From init on, when Flutter's handler is surely set: the flow repeats its value first.
        demandWatch?.cancel()
        demandWatch = scope.launch(Dispatchers.Main) {
            ServiceState.vpnDemandedBySystem.collect { demanded ->
                channel.invokeMethod("vpnDemanded", demanded)
            }
        }
        NetworkObserver.start()
        ServiceController.setEventListener(::sendEvent)
            .onSuccess { result.success("") }
            .onFailure { error -> result.success(error.message.orEmpty()) }
    }

    private fun shutdown(result: MethodChannel.Result) {
        ServiceController.setEventListener(null)
        result.success(true)
    }

    private fun invokeMethod(call: MethodCall, result: MethodChannel.Result) {
        val data = call.arguments as? String
        if (data == null) {
            result.error("INVALID_ARGUMENT", "Method call payload must be a string", null)
            return
        }
        ServiceController.invokeMethod(data) { response ->
            result.success(response)
        }.onFailure { error ->
            result.error("CORE_ERROR", error.message, null)
        }
    }

    private fun getRunTime(result: MethodChannel.Result) {
        scope.launch {
            result.success(ServiceState.awaitRunTime())
        }
    }

    private fun syncState(call: MethodCall, result: MethodChannel.Result) {
        val data = call.arguments as? String
        val state = runCatching {
            gson.fromJson(data, SharedState::class.java)
        }.getOrNull()
        if (state == null) {
            result.success("Invalid shared state")
            return
        }
        ServiceState.syncSharedState(state)
        result.success("")
    }

    private fun start(call: MethodCall, result: MethodChannel.Result) {
        commandRevision = call.arguments as? Int ?: commandRevision
        val revision = commandRevision
        // Acknowledge the command immediately. Consent and service startup can finish much later.
        val outcome = ServiceState.requestStart { request ->
            scope.launch(Dispatchers.Main) {
                if (revision == commandRevision && ServiceState.captureRequestToken() === request) {
                    channel.invokeMethod("vpnStarted", revision)
                }
            }
        }
        reportOutcome(revision, outcome)
        result.success(true)
    }

    private fun reportOutcome(revision: Int, outcome: kotlinx.coroutines.Deferred<Boolean>) {
        scope.launch(Dispatchers.Main) {
            val started = runCatching { outcome.await() }.getOrNull() ?: return@launch
            if (revision == commandRevision) {
                channel.invokeMethod(if (started) "runConfirmed" else "runFailed", revision)
            }
        }
    }

    private fun stop(call: MethodCall, result: MethodChannel.Result) {
        commandRevision = call.arguments as? Int ?: commandRevision
        val revision = commandRevision
        val outcome = ServiceState.requestStop()
        scope.launch(Dispatchers.Main) {
            if (runCatching { outcome.await() }.getOrNull() == true && revision == commandRevision) {
                channel.invokeMethod("stopConfirmed", revision)
            }
        }
        result.success(true)
    }

    private fun restart(call: MethodCall, result: MethodChannel.Result) {
        commandRevision = call.arguments as? Int ?: commandRevision
        reportOutcome(commandRevision, ServiceState.requestRestart())
        result.success(true)
    }

    // Read on the platform thread, where start and stop arrive: revision and intent are one instant.
    fun notifyStopped() {
        scope.launch(Dispatchers.Main) {
            if (!ServiceState.isRunRequested) {
                channel.invokeMethod("stopped", commandRevision)
            }
        }
    }

    // A start Flutter sent while this waited for the main thread is newer than the stop.
    fun notifyStopRequested() {
        scope.launch(Dispatchers.Main) {
            if (!ServiceState.isRunRequested) {
                channel.invokeMethod("stopRequested", commandRevision)
            }
        }
    }

    private fun sendEvent(value: ByteArray) {
        val message = StandardMethodCodec.INSTANCE.encodeMethodCall(MethodCall("event", value))
        scope.launch(Dispatchers.Main) {
            messenger.send(SERVICE_CHANNEL, message)
        }
    }

    private companion object {
        val SERVICE_CHANNEL = "${Components.PACKAGE_NAME}/service"
        val CORE_CHANNEL = "${Components.PACKAGE_NAME}/core"
    }
}

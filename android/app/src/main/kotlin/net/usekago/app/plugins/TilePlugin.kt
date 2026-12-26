package net.usekago.app.plugins

import android.app.StatusBarManager
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.os.Build
import net.usekago.app.TileService
import net.usekago.app.common.Components
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class TilePlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        context = flutterPluginBinding.applicationContext
        channel =
            MethodChannel(flutterPluginBinding.binaryMessenger, "${Components.PACKAGE_NAME}/tile")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    fun handleStart(onAnswered: () -> Unit) {
        val answered = object : MethodChannel.Result {
            override fun success(result: Any?) = onAnswered()

            override fun error(code: String, message: String?, details: Any?) = onAnswered()

            override fun notImplemented() = onAnswered()
        }
        channel.invokeMethod("start", null, answered)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "availability" -> result.success(
                when {
                    TileService.isPresent(context) -> "present"
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                        context.getSystemService(StatusBarManager::class.java) != null -> "requestable"
                    else -> "manual"
                },
            )
            "requestAdd" -> requestAdd(result)
            else -> result.notImplemented()
        }
    }

    private fun requestAdd(result: MethodChannel.Result) {
        if (TileService.isPresent(context)) {
            result.success("alreadyAdded")
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success("unavailable")
            return
        }
        try {
            val manager = context.getSystemService(StatusBarManager::class.java)
                ?: return result.success("unavailable")
            val component = ComponentName(context, TileService::class.java)
            val info = context.packageManager.getServiceInfo(
                component,
                PackageManager.ComponentInfoFlags.of(0L),
            )
            manager.requestAddTileService(
                component,
                info.loadLabel(context.packageManager),
                Icon.createWithResource(context, info.iconResource),
                context.mainExecutor,
            ) { outcome ->
                val answer = when (outcome) {
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED -> "added"
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED -> "alreadyAdded"
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_NOT_ADDED -> "declined"
                    else -> "unavailable"
                }
                if (answer == "added" || answer == "alreadyAdded") {
                    TileService.rememberPresence(context, true)
                }
                result.success(answer)
            }
        } catch (_: PackageManager.NameNotFoundException) {
            result.success("unavailable")
        } catch (_: RuntimeException) {
            // The system can refuse a request if the app left the foreground.
            result.success("unavailable")
        }
    }
}

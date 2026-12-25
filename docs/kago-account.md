# KAGO VPN account integration

## How it works

The Flutter client talks to the public cabinet at `https://my.usekago.net/api`. It does not need an administrator token or a separate mobile backend.

- The sign-in form reads `GET /auth/methods`. It offers email codes when email is enabled without a CAPTCHA. If a CAPTCHA is required, use Telegram or the website and manual import.
- Email uses `POST /auth/email/code` and `POST /auth/email/verify`. Telegram requests `POST /auth/telegram/deeplink` with `confirm_in_bot`, opens the KAGO bot and checks `POST /auth/telegram/actions/check` until confirmation, cancellation or expiry.
- The client keeps the bearer token in memory and saves the refresh and CSRF cookies in platform secure storage. It sends the cookie pair and CSRF header only to refresh and logout. Browser links carry no app credentials. While offline, signing out clears local credentials but cannot revoke the server session.
- The account reads `GET /users/me` and `GET /subscriptions/me`. Active plans with HTTPS links go through the normal subscription downloader, device headers and core validation. The first added profile becomes selected if nothing was selected. A download alone never presses Connect.
- The app reuses exact URL matches. For a reissued key, it updates the profile previously created for that account and subscription ID only if its URL still matches the saved fingerprint. An edited URL is treated as a separate user profile. The app keeps existing profiles on sync errors and session expiry. Explicit sign-out removes unchanged, automatically added profiles.
- Subscription URLs and configurations have the same storage and backup behavior as manually imported profiles. Never attach raw backups, cookies, Telegram challenges or email codes to support tickets.

## Subscription actions

- **Devices** reads `GET /subscriptions/me/{id}/devices` on demand. A matching local identifier marks this device. The app keeps the identifiers out of the list and support chat. Removing another device requires confirmation, then uses `DELETE /subscriptions/me/{id}/devices/{hwid}` and reloads the list. A device with a valid subscription link can register again.
- If device limits blocked setup, free a slot, return to the plan and choose **Retry setup**. This retries even when a profile with the same URL already exists.
- **Renew** opens `/?sub={id}&renew=1` in the cabinet. The cabinet decides which plans can be renewed or changed. Payments stay in the browser and the client refreshes when you return.
- **Support** starts a chat with the plan name visible. Only the subscription ID is added to the ticket request. The app checks the signed-in account and subscription before making device or support requests.

## In-app support

Tap the headset on the KAGO account screen or choose **Settings → Support chat**. The header shows the chat identity and connection status. **Talk to a person** prepares an editable request. Press **Send** to deliver it. If chat is unavailable, the external link opens Telegram support separately.

The signed-in client requests a fresh ticket from `POST /support/intergram/session` for each connection to the cabinet. Guests use the public site at `https://usekago.net` with a separate random conversation ID in secure storage. Clearing app data deletes this ID. Failed account registration never switches to a guest session.

Both endpoints use Socket.IO text events over Engine.IO v4 polling at `/intergram/socket.io/`. The client retrieves available history from Intergram, deduplicates by message ID and reuses that ID on retry. The chat is active while its screen is open. Drafts and the transcript stay in memory. The support service may retain messages. The app does not attach logs, device identifiers or VPN profiles to the chat.

## Release checks

1. On Android and Windows, start with a clean install. Check that declining the disclaimer prevents account requests. Sign in with a test email, then repeat with Telegram and confirm on a second device.
2. With two active plans and one expired plan, verify both active profiles appear once. Tap Connect on the second plan, approve the platform VPN prompt if needed, verify routing, then disconnect.
3. Restart, refresh twice and rotate one key in the cabinet. Verify that the original profile ID and custom settings survive. Check that a failed download preserves the previous configuration.
4. Test an empty account, buy a test plan in the cabinet and return. Verify that refresh adds it. Check offline startup, a rejected session, and a full device limit.
5. Sign out while connected. Confirm that the connection stops and only automatically added profiles are removed. Verify that clearing app data also prevents session restoration.
6. On a staging support deployment, try both guest and account chats. Drop the network while sending, reconnect and retry an unconfirmed message. Confirm one delivery, a live operator reply, and isolation of account and guest history.

## Suggested next steps

1. **Device names.** Let customers rename devices so two phones of the same model are easier to tell apart.
2. **Connection help.** Offer a short check of account availability, configuration validity and tunnel status. Let the user review a redacted report before sharing anything with support.
3. **Renewal and usage warnings.** Reuse the existing expiry reminders. Take users to the affected plan and display quota warnings only for metered traffic.
4. **Private backups.** Offer an option to exclude account profiles from backups and fetch them again after sign-in on a new device.

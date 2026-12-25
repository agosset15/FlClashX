# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Users

Ordinary, non-technical people in Russia who have lost access to blocked sites and apps and want it back without having to learn how an encrypted connection works. They are mostly on phones, often coming from a link in Telegram, and judge the service in the first minute: does it connect with one button, and can they trust it with their money. They do not want settings, protocols or choices they cannot evaluate.

A smaller group of advanced users exists (they pick FlClashX for routing control), but it does not set the product's defaults.

## Product Purpose

KAGO is a subscription service for encrypted internet connections that restores access to the open internet from Russia. The website sells the subscription (`/plans`, `/purchase`), helps people install a client and connect (`/download`, FAQ guides, `/help`), and hosts the customer cabinet (`/my`): subscription status, the connect key, devices, promo codes, account and the referral program.

Success is a visitor who connects on the first try, stays connected, and renews because it keeps working, not because they forgot to cancel.

## Positioning

- **Optional auto-renewal.** Choose a one-time payment or enable automatic renewal where the payment method and term support it. You can turn it off in the cabinet.
- **Human support.** Real people answer via Telegram (@KaGoHelp) and email (kago@kago.pro), typically within hours.
- **Simplicity.** One subscription covers every device on the plan; connecting is one button in the cabinet or the bot.

## Operating Context

- **Telegram is a first-class channel.** The bot @KAGO_app issues the free trial (trial is Telegram-only, for anti-abuse verification), hands out referral links, and can manage the subscription. The site links to it rather than duplicating it.
- **Accounts:** email + password, or Telegram login (OIDC); a Telegram account can be linked to an email account.
- **Connecting.** The cabinet's «Подключиться» opens setup instructions for the user's device. Users can also copy the key into a client. On Android and Windows, recommend only the KAGO app. We develop and support it ourselves, and it works best with our service. Recommend RabbitHole on iOS and FlClashX on macOS and Linux. Happ is an alternative on iOS and macOS.
- **Personal servers are available on request.** On `/personal`, users contact the team via Telegram (@KaGoHelp) or email (kago@kago.pro) and explain what they want to use the server for. The KAGO team creates and configures a server with a dedicated IP for each customer.
- **Payment:** through the backend's configured gateways (card/SBP, Telegram Stars, crypto, and others). Where supported, checkout includes separate consent for recurring charges and shows their amount and interval. A purchase is confirmed on `/my` after the gateway returns.
- **Support:** Telegram and email links on `/help`.
- **Operator:** a self-employed individual (НПД) under Russian law, per the user agreement (`/terms`, `public/kago_oferta.docx`).

## Capabilities and Constraints

- Protocol VLESS + REALITY, which the FAQ describes as not detectable by blocking systems; an LTE bypass route exists for when all other servers are unreachable, and traffic limits apply only to it.
- Plans differ by device limit and features such as routing and priority support. The promo site uses static plan summaries from `src/lib/publicPlans.ts`. The cabinet shows current checkout prices and available billing periods.
- No activity logs are kept; the service does not see which sites users visit (FAQ, Privacy Policy).
- Referral program: an invited friend's purchase earns the referrer free days; top referrers can earn lifetime access.
- The Next.js site links to the Remnashop cabinet for accounts and checkout.
- Russian is the default. English pages use the /en prefix. The header switches languages on the current page.

## Brand Commitments

- Name: **KAGO** (wordmark with the penguin logo mark, `src/components/KagoLogo.tsx`, `public/brand/`).
- Voice: plain, warm, reassuring Russian; addresses the user as «вы»; no technical jargon in primary copy; never alarmist.

## Evidence on Hand

- Real, citable facts: protocol, no-logs policy, device limits, auto-renewal terms, support channels and hours as stated in the FAQ, `/plans`, `/help` and the legal pages.
- **Absent, do not fabricate:** testimonials, user counts, ratings, press mentions, live server telemetry (speeds, ping, uptime percentages). The site previously showed made-up "live" status numbers; they were removed and must not return unless backed by a real status source.

## Product Principles

1. **Never claim what the service cannot show.** Every promise on a page must already be true in the FAQ, plans or legal text, and every number must come from real data.
2. **One honest path to connected.** The visitor's next step should always be obvious: try it in Telegram, buy, install, press «Подключиться».
3. **Clear payment terms.** Ask for separate consent before enabling auto-renewal. Show the recurring charge, its interval, and how to cancel. Explain how refunds work.
4. **A person is always reachable.** Support links are never more than a step away, especially at payment and connection moments.
5. **Plain words over protocol talk.** Technical terms appear only as supporting proof, never as the headline.

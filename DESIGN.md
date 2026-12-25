---
name: KAGO
description: Marketing site and customer cabinet for encrypted internet connections — Signal Cobalt on ice-blue, one Onest family.
colors:
  signal-cobalt: "#2B5FD0"
  cobalt-deep: "#1E47A8"
  ice-wash: "#E8F0FF"
  ice-tint: "#D2E1FF"
  cobalt-fill: "#2B5FD0"
  cobalt-fill-hover: "#1E47A8"
  go-green: "#15803D"
  go-green-wash: "#E7F8EE"
  go-green-border: "#BBF0CE"
  ink-navy: "#13203F"
  slate-body: "#42526B"
  slate-muted: "#52627A"
  slate-hint: "#5B6B84"
  surface-white: "#FFFFFF"
  page-frost: "#EDF2FA"
  surface-mist: "#F4F8FE"
  surface-mist-2: "#EEF3FB"
  border-cool: "#E2E8F0"
  border-faint: "#EAEFF7"
  night-navy: "#16223F"
  night-navy-2: "#1E2E54"
  footer-navy: "#1E2A4A"
  telegram-blue: "#229ED9"
  telegram-fill: "#1876AB"
  error-red: "#DC2626"
  danger-red: "#DC2626"
  amber-bg: "#FFFBEB"
  amber-tint: "#FEF3C7"
  amber-border: "#FDE68A"
  amber-text: "#92400E"
  amber-icon: "#B45309"
  brand-ink-blue: "#1A4780"
  logo-ink: "#0B0B0F"
typography:
  display:
    fontFamily: "Onest, sans-serif"
    fontSize: "clamp(2.125rem, 1.4rem + 2.6vw, 2.75rem)"
    fontWeight: 800
    lineHeight: 1.15
  page-title:
    fontFamily: "Onest, sans-serif"
    fontSize: "clamp(2rem, 1.6rem + 1.6vw, 2.5rem)"
    fontWeight: 800
    lineHeight: 1.15
  app-title:
    fontFamily: "Onest, sans-serif"
    fontSize: "clamp(1.625rem, 1.2rem + 1.4vw, 2.125rem)"
    fontWeight: 900
    lineHeight: 1.1
  heading-lg:
    fontFamily: "Onest, sans-serif"
    fontSize: "1.875rem"
    fontWeight: 900
    lineHeight: 1.15
  heading:
    fontFamily: "Onest, sans-serif"
    fontSize: "clamp(1.5rem, 1.3rem + 0.8vw, 1.75rem)"
    fontWeight: 800
    lineHeight: 1.2
  title-lg:
    fontFamily: "Onest, sans-serif"
    fontSize: "1.375rem"
    fontWeight: 800
    lineHeight: 1.3
  title:
    fontFamily: "Onest, sans-serif"
    fontSize: "1.25rem"
    fontWeight: 800
    lineHeight: 1.3
  lead:
    fontFamily: "Onest, sans-serif"
    fontSize: "1.125rem"
    fontWeight: 700
    lineHeight: 1.4
  body:
    fontFamily: "Onest, sans-serif"
    fontSize: "1rem"
    fontWeight: 400
    lineHeight: 1.6
  body-sm:
    fontFamily: "Onest, sans-serif"
    fontSize: "0.9375rem"
    fontWeight: 500
    lineHeight: 1.5
  secondary:
    fontFamily: "Onest, sans-serif"
    fontSize: "0.875rem"
    fontWeight: 400
    lineHeight: 1.5
  label:
    fontFamily: "Onest, sans-serif"
    fontSize: "0.8125rem"
    fontWeight: 700
    lineHeight: 1.4
  caption:
    fontFamily: "Onest, sans-serif"
    fontSize: "0.75rem"
    fontWeight: 600
    lineHeight: 1.4
  meta:
    fontFamily: "Onest, sans-serif"
    fontSize: "0.6875rem"
    fontWeight: 500
    lineHeight: 1.4
  mono:
    fontFamily: "ui-monospace, SFMono-Regular, Menlo, monospace"
    fontSize: "0.8125rem"
    fontWeight: 400
    lineHeight: 1.4
rounded:
  xs: "4px"
  sm: "8px"
  button: "10px"
  md: "12px"
  card: "14px"
  lg: "16px"
  panel: "18px"
  xl: "20px"
  hero: "22px"
  sheet: "24px"
  pill: "999px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  xl: "24px"
  2xl: "32px"
  3xl: "48px"
  4xl: "64px"
components:
  button-primary:
    backgroundColor: "{colors.cobalt-fill}"
    textColor: "{colors.surface-white}"
    typography: "{typography.body-sm}"
    rounded: "{rounded.button}"
    padding: "12px 24px"
  button-primary-hover:
    backgroundColor: "{colors.cobalt-fill-hover}"
  button-secondary:
    backgroundColor: "{colors.ice-wash}"
    textColor: "{colors.signal-cobalt}"
    rounded: "{rounded.button}"
    padding: "12px 24px"
  button-secondary-hover:
    backgroundColor: "{colors.ice-tint}"
  input:
    backgroundColor: "{colors.surface-mist}"
    textColor: "{colors.ink-navy}"
    typography: "{typography.body}"
    rounded: "{rounded.sm}"
    padding: "12px 14px"
  input-focus:
    backgroundColor: "{colors.surface-white}"
  card:
    backgroundColor: "{colors.surface-white}"
    rounded: "{rounded.lg}"
    padding: "24px"
  plan-card:
    backgroundColor: "{colors.surface-white}"
    rounded: "{rounded.lg}"
    padding: "28px"
  plan-card-popular:
    backgroundColor: "{colors.ice-wash}"
  nav-link:
    textColor: "{colors.slate-muted}"
    typography: "{typography.secondary}"
    rounded: "{rounded.sm}"
    padding: "6px 12px"
  nav-link-active:
    backgroundColor: "{colors.ice-wash}"
    textColor: "{colors.signal-cobalt}"
  badge-pill:
    backgroundColor: "{colors.ice-wash}"
    textColor: "{colors.signal-cobalt}"
    typography: "{typography.caption}"
    rounded: "{rounded.pill}"
    padding: "4px 12px"
  cta-block:
    backgroundColor: "{colors.ice-wash}"
    rounded: "{rounded.lg}"
    padding: "48px 40px"
  subscription-hero:
    backgroundColor: "{colors.night-navy}"
    textColor: "{colors.surface-white}"
    rounded: "{rounded.hero}"
  header:
    backgroundColor: "{colors.surface-white}"
    height: "56px"
---

# Design System: KAGO

## Overview

**Creative North Star: "The Clear Channel"**

KAGO sells an unobstructed connection, and the interface behaves like one: open lanes of ice-blue wash, a single confident Signal Cobalt that marks the way forward, and nothing in between that the visitor has to fight. The mood is calm, trustworthy and friendly. Surfaces are soft and tinted rather than stark; headings are heavy (800) Onest that reads warm, not technical; copy is English. Density is moderate on marketing pages and slightly tighter in the cabinet (`/my`), where cards stack into a two-column grid.

The system is light-first with a full dark theme driven by `data-theme` on `<html>`. Every surface, text and border color is a CSS custom property in `src/app/globals.css`, so the same component reads correctly in both themes. One deliberate exception lifts the mood: the cabinet's subscription hero is a deep night-navy gradient panel with soft radial glows, the one place the system goes dark-on-light to say "this is your connection, and it's on."

Motion is small and reassuring: a 0.97 press scale, 2px hover lift on selectable cards, a 12px fade-up reveal on scroll, and a pulsing green "online" dot. Nothing spins for show.

**Key Characteristics:**
- One accent (Signal Cobalt) on cool ice-blue tints; green reserved for "connected / success".
- Single type family (Onest, variable 100–900), hierarchy carried by weight 800 vs 400.
- Gently rounded everything: 8–20px corners, pill badges.
- Soft-lifted depth: tonal tint first, one navy-tinted ambient shadow.
- Light and dark themes from the same token names.

## Colors

A cool, low-chroma blue-grey field carrying one saturated cobalt and a reserved green.

### Primary
- **Signal Cobalt** (`--color-primary`): primary buttons, active nav, links, step numbers, stat values, the second line of the hero H1. The "go" color.
- **Cobalt Deep** (`--color-primary-strong`): hover/pressed state of primary buttons; badge text that needs more contrast.
- **Ice Wash** (`--color-primary-light`): hero and plans-hero backgrounds, CTA block, secondary-button fill, nav hover/active fill, popular plan card fill, icon tiles.
- **Ice Tint** (`--color-primary-tint`): borders of secondary buttons, trial tip and popular plan card; secondary-button hover fill; text selection.
- **Cobalt Fill / Fill Hover** (`--color-primary-fill`, `--color-primary-fill-hover`): every solid cobalt surface carrying white text or icons (buttons, step numbers, avatar, active icon tiles). Identical to Signal Cobalt in light; deeper than the accent in dark so white text holds 4.5:1.

### Secondary
- **Go Green** (`--color-success`, plus `-bg` wash and `-border`): connection-live dots, active-subscription status, green icon tiles, plan feature checkmarks. Toasts use the solid `--color-success-fill` / `--color-danger-fill`, which stay the same in both themes.

### Neutral
- **Ink Navy** (`--color-text-h`): headings and input text.
- **Slate Body** (`--color-text-body`): running body copy.
- **Slate Muted** (`--color-text-muted`): descriptions, subtitles, idle nav links.
- **Slate Hint** (`--color-text-hint`): captions, notes, divider labels, missing-feature crosses.
- **Surface White** (`--color-bg`): cards, header, modals.
- **Page Frost** (`--color-page-bg`): the body background behind everything.
- **Surface Mist / Mist 2** (`--color-surface`, `--color-surface2`): input fills, stats bar, feature cards, skeleton shimmer, count chips.
- **Border Cool / Border Faint** (`--color-border`, `--color-border-light`): card and input strokes / header rule and quiet dividers.
- **Night Navy / Night Navy 2** (`--color-navy`, `--color-navy2`): cabinet subscription hero gradient.
- **Footer Navy** (`#1E2A4A`, hard-coded): the footer, which stays dark in both themes. Its text runs `#94A3B8` (links, tagline), `#8E9CB3` (copyright), `#82A6F9` (Telegram link).

### Functional
- **Telegram Blue** (`--color-tg`): Telegram text accents. The Telegram login button fills with the deeper `--color-tg-fill` so its white label passes AA.
- **Error Red / Danger Red** (`--color-error`, `--color-danger`): field errors, error toasts, destructive actions.
- **Amber** (`--color-amber-bg` / `-tint` / `-border` / `-text` / `-strong` / `-icon`): warnings, connection alert, FAQ caution notes, the gold reward card. Themed like everything else: light washes in light mode, deep brown-gold in dark (`#1F1A0C` background, `#FDE68A` text). Inside the always-dark cabinet hero, the expiry warning keeps its own literal amber.
- **Brand Ink Blue / Logo Ink** (`--color-brand`, `--color-logo-ink`): designer brand palette; logo ink flips to white in dark mode.

### Dark theme
`html[data-theme="dark"]` remaps the same tokens: cobalt lightens to `#5B8CF5` (deep `#82A6F9`) for text while fills go to `#3563D4` (hover `#2A55BD`), washes become deep navies (`#17243F` / `#213256`), page goes to `#080B14` with cards on `#121A2E`, text runs `#EEF3FB` → `#808EAB`, borders `#283452` / `#1E2842`, green `#34D671`, shadows switch to black at .5/.65.

**The 4.5 Floor Rule.** Every text token clears 4.5:1 on every surface it sits on, in both themes, Ice Wash included. Hint is the faintest tier and still passes; dim with a lighter token, never with `opacity`.

**The One Signal Rule.** Signal Cobalt is the only accent. Every interactive "next step" uses it; nothing decorative does. Green means connected or succeeded, never "click me".

**The Token-Only Rule.** Surfaces, text and borders always use `var(--color-*)` so both themes work. Raw hex is allowed only for white-on-cobalt text, the footer, and inside the always-dark subscription hero.

## Typography

**Display Font:** Onest (with sans-serif)
**Body Font:** Onest (with sans-serif)

**Character:** One variable family does everything. Heavy 800 headings feel friendly and solid; 400 body stays airy at 1.6 line height. Hierarchy comes from weight and color (Ink Navy vs Slate Muted), not from a second typeface.

**Delivery.** The site bundles Onest's variable WOFF2 subsets and license in `public/fonts/onest`. The layout preloads the Latin font and preloads Cyrillic for Russian pages. Both `--font-heading` and `--font-body` use Onest from `src/app/fonts.css`.

### Hierarchy
Every `font-size` is a `--text-*` token from `globals.css`, in rem so browser text settings scale it. Fluid steps exist only for titles that should grow with the screen.
- **Display** (`--text-display`, 34→44px, 800, 1.15): the home and referral heroes. The home H1 splits into an Ink Navy line and a Signal Cobalt line.
- **Page title** (`--text-page-title`, 32→40px, 800): heroes of plans, download, FAQ, help, referral program and legal pages.
- **App title** (`--text-app-title`, 26→34px, 900, `-1px` tracking): the cabinet greeting.
- **Heading** (`--text-heading`, 24→28px, 800): section titles, CTA block, auth card, error and 404 titles. **Heading large** (`--text-heading-lg`, 30px, 900): cabinet hero titles and desktop plan prices.
- **Title** (`--text-title`, 20px, 800): card, plan and popup titles. **Title large** (`--text-title-lg`, 22px): prices and emphasised titles.
- **Lead** (`--text-lead`, 18px): leads and compact card names.
- **Body** (`--text-body`, 16px, 400, 1.6): running text, inputs, FAQ answers, guide and legal prose. **Body small** (`--text-body-sm`, 15px): buttons and short descriptions.
- **Secondary** (`--text-secondary`, 14px, 1.5): card copy, plan features, nav links. The most-used step.
- **Label** (`--text-label`, 13px, 700): form labels, notes, footer column headings (uppercase, 0.6px tracking).
- **Caption / Meta** (`--text-caption` 12px, `--text-meta` 11px, 500–600): badges, stat labels, field errors, copyright.

- **Mono** (system `ui-monospace` stack, 13px): only for strings people copy and compare character by character, like the referral link. Never a display or "technical" costume.

Headings use `text-wrap: balance`, paragraphs and list items `text-wrap: pretty`. Prices, counters and stats use `tabular-nums`. Long-form prose (legal) is capped at `57ch`, about 72 Cyrillic characters a line.

**The Weight-Not-Face Rule.** Never add a second family for contrast. Use 800 against 400, and Ink Navy against Slate.

**The Token-Size Rule.** Never write a literal `font-size`; pick the role token. The only literals are emoji glyph sizes and the 404 page's oversized numerals.

## Layout

A centered `.container` (max 1200px, 24px side padding, 12px under 480px). The cabinet narrows to 1080px. The sticky header is 56px tall with the same 1200px inner width.

Sections breathe vertically at 48–64px on marketing pages (`plans-section` 48px top / 64px bottom, plans hero 60px). Cards use 24–28px internal padding, dropping to 16–20px on phones. Gaps inside lists step 8 → 10 → 12 → 16 → 20px.

Mobile-first: the home hero stacks with full-width buttons, then at ≥768px becomes two columns (content + floating status card) with 56px × 64px padding and auto-width buttons (min 180px). Plans go from 3 columns to a single centered 480px column at ≤900px. The cabinet grid is `1.15fr 1fr`.

Breakpoints in use: 480px (phone), 640px (small tablet), 767/768px (nav collapses to burger + bottom drawer; home goes two-column), 900px (plans grid).

Between 768 and 1023px the home hero tightens its gutters to 32px and caps the status card at 300px, so the headline keeps a usable column on tablets in portrait.

**Touch.** Hover lifts (`translateY(-2px)` + shadow) sit inside `@media (hover: hover)` so they don't stick after a tap. Under `@media (pointer: coarse)` small icon controls grow to 44px, wherever the breakpoint puts them. Anything that can be taller than a landscape phone (≈360px) scrolls: popup overlays top-align with `margin-block: auto` on the panel (centred when it fits, scrollable when it doesn't) and the mobile drawer caps at `100dvh`. Inner scroll areas use `overscroll-behavior: contain`. Mobile browser chrome takes the header colour per theme via `viewport.themeColor`.

## Elevation & Depth

Soft-lifted. Depth comes first from tone — Page Frost behind White cards, Ice Wash panels, Mist inputs — and second from a single navy-tinted ambient shadow (`--color-shadow`, `rgba(20,40,90,.10)`) that turns to black in dark mode.

### Shadow Vocabulary
- **Resting card** (`0 2px 14px var(--color-shadow)`): cabinet cards.
- **Ambient lift** (`0 4px 24px var(--color-shadow)`): auth card, plan card on hover, home status card.
- **Hover lift** (`0 4px 20px var(--color-shadow)` + `translateY(-2px)`): selectable plan-preview cards.
- **Hero lift** (`0 18px 50px var(--color-shadow)`): cabinet subscription hero.
- **Overlay** (`0 20px 60px rgba(15,23,42,.18)`): modals and popups, over a `rgba(15,23,42,.5)` scrim.
- **Drawer** (`0 -8px 40px var(--color-shadow)`): mobile bottom sheet.
- **Status halo** (`0 0 0 3–4px` green at .2–.25): live dots.

**The Tint-Before-Shadow Rule.** Reach for a tonal surface change before a shadow. Shadows are always soft, large-blur and navy-tinted; never hard or grey-black in light mode.

## Shapes

Gently rounded throughout, on one scale: 4px (tiny chips), 8px (inputs, small controls), 10px (buttons), 12px (feature and step cards, icon tiles), 14px (selectable plan and device cards), 16px (plan, auth, CTA cards), 18px (cabinet cards), 20px (modals), 22px (cabinet hero), 24px (mobile sheet top corners). Badges, chips and counters are full pills (999px). Avatars, step numbers and status dots are circles. Don't introduce an in-between value.

Borders are thin and cool: 1px Border Cool on cards and inputs, 1.5px Ice Tint on secondary buttons and highlighted panels, 2px Border Faint on home feature cards.

## Components

### Buttons
Soft, tactile, reassuring.
- **Shape:** gently rounded (10px).
- **Primary:** Cobalt Fill, white Onest 700 at 15px, `12px 24px`, line-height 1, optional leading icon with 8px gap.
- **Hover / Active:** fill deepens to Cobalt Fill Hover over 0.15s; press scales to 0.97.
- **Focus:** a 2px Signal Cobalt outline offset 2px on `:focus-visible`, set globally.
- **Secondary:** Ice Wash fill, Signal Cobalt text at weight 500, 1.5px Ice Tint border; hover fills with Ice Tint.
- **Hero variants:** full-width on mobile, 15px vertical padding, 12px radius.
- **On-dark (cabinet hero):** white button with navy text and a dark drop shadow; "soft" and "ghost" variants use translucent white fills and 1.5px white borders. An "urgent" renew state pulses a white halo (disabled under `prefers-reduced-motion`).

### Chips / Badges
- **Style:** pill (999px), Ice Wash fill, Signal Cobalt text, 12–13px weight 500–600; hero badge adds a 1px Ice Tint border.
- **Status:** on the dark hero, a green-tinted pill with a pulsing dot (active) or a translucent white pill with an amber dot (warning).
- **Counter:** Mist 2 fill, 1px border, muted 12px text.

### Cards / Containers
- **Corner Style:** 12px (feature, step), 16px (plan, auth, CTA block), 18px (cabinet).
- **Background:** Surface White; Surface Mist for feature cards; Ice Wash for the popular plan and CTA block.
- **Shadow Strategy:** see Elevation; plan cards are flat at rest and lift on hover.
- **Border:** 1–1.5px Border Cool; popular plan swaps to Ice Tint.
- **Internal Padding:** 24–28px desktop, 16–20px mobile.
- **Icon tile:** 38–40px square, 10–11px radius, Ice Wash with cobalt icon (or green wash with green icon).

### Inputs / Fields
- **Style:** Surface Mist fill, 1px Border Cool, 8px radius, `12px 14px`, 15px Ink Navy text; label above in 13px weight 700.
- **Focus:** border turns Signal Cobalt and fill lifts to Surface White; keyboard focus adds a 3px ring (`--color-focus-ring`, cobalt at 35%).
- **Error:** border turns Error Red, 12px red message below.

### Navigation
- **Desktop header:** sticky 56px white bar with a faint bottom rule. Logo left, then 14px Slate Muted links in 8px-radius hit areas; hover and active get Ice Wash fill with cobalt text (active also weight 600). Account link, a 36px bordered theme toggle, and a primary "Купить" CTA sit at the right.
- **Mobile (<768px):** links collapse to a 40px burger that opens a bottom-sheet drawer (24px top radius, drag handle, spring ease `cubic-bezier(0.32,0.72,0,1)` over 0.32s) over a blurred navy scrim. Drawer rows are 16px links with 38px icon tiles and chevrons; active row fills Ice Wash with a solid cobalt icon tile. A full-width primary CTA closes the sheet.
- **Footer:** always-dark Footer Navy, slate links that turn white on hover, uppercase column headings.

### Subscription Hero (signature)
The cabinet's headline panel: 22px-radius card with a 135° gradient from Night Navy through Night Navy 2 to Cobalt Deep, two blurred radial glows (cobalt top-right, green bottom-left), white typography, a status pill, stat cells and a green gradient progress bar. It's the only always-dark surface inside page content.

Its job is the cabinet's primary task: find and tap «Подключиться». The white button sits alone in the right column with one line saying what it opens; it is the hero's only white button. The quiet text links «Скачать приложение» and «Скопировать ключ» sit in a row under the plan name on desktop, ending level with the action column, and follow the connect button on phones. The status pill names the subscription state («Подписка активна», «Пробный период», «Бессрочная подписка»), never "connected": the site cannot see the tunnel. Renewal sits under the connect button when 7 or fewer days are left or on a trial, as the soft button with the urgent halo (never a second white button); otherwise it waits in the row below the stats. Destructive key actions (reissue) live in the devices card behind a confirm dialog, never in the hero.

### Modals
White 20px-radius panel, max 440px wide, 36px × 32px padding, overlay shadow, scrim fade 0.2s and panel scale-in from 0.95 with 8px rise over 0.22s. 44px close button top-right (Lucide `X`, 18px). Each panel carries `role="dialog"`, `aria-modal` and an `h2` title wired through `aria-labelledby`, and uses `useDialog` (`src/hooks/useDialog.ts`) for focus-in, Tab trapping, Escape, scroll lock and focus return. Six-digit email codes use the shared `CodeInput`.

### Toasts
One component (`src/components/Toast.tsx`), top-right under the header. Errors (`--color-danger-fill`, `role="alert"`, 6s) and confirmations (`--color-success-fill`, `role="status"`, 4s); white 14px/500 text, 12px radius. Never show an error in the success colour or the reverse.

### Load failures
A section that fails to load says so and offers "Повторить" in place. An unknown state is never shown as an empty or negative one (no "no devices" or "subscription inactive" on a failed request).

## Do's and Don'ts

### Do:
- **Do** use `var(--color-*)` tokens for every surface, text and border so dark mode works unchanged.
- **Do** keep Signal Cobalt for actions and active states; use Ice Wash and Ice Tint for supporting fills and borders.
- **Do** set headings in Onest 800 and body in Onest 400; build hierarchy with weight and Ink Navy vs Slate.
- **Do** keep corners between 8px and 22px, and use full pills for badges.
- **Do** give pressable elements the 0.97 press scale and 0.15s color transitions.
- **Do** wrap looping animations in `prefers-reduced-motion: reduce`; `globals.css` already lands scroll reveals in place and stops the shimmer.
- **Do** use `--color-primary-fill` (not `--color-primary`) for any cobalt surface under white text.

### Don't:
- **Don't** introduce a second accent hue; green is reserved for success / connected states.
- **Don't** declare any family other than `var(--font-body)` / `var(--font-heading)`; nothing else is loaded.
- **Don't** use hard or grey-black shadows in light mode; keep them navy-tinted and soft.
- **Don't** hard-code light-theme hex for surfaces or text outside the footer and the subscription hero.
- **Don't** use square corners or sharp-edged containers.

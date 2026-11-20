---
name: Aurora Light
colors:
  surface: '#faf8ff'
  surface-dim: '#d2d9f4'
  surface-bright: '#faf8ff'
  surface-container-lowest: '#ffffff'
  surface-container-low: '#f2f3ff'
  surface-container: '#eaedff'
  surface-container-high: '#e2e7ff'
  surface-container-highest: '#dae2fd'
  on-surface: '#131b2e'
  on-surface-variant: '#4a4455'
  inverse-surface: '#283044'
  inverse-on-surface: '#eef0ff'
  outline: '#7b7487'
  outline-variant: '#ccc3d8'
  surface-tint: '#732ee4'
  primary: '#630ed4'
  on-primary: '#ffffff'
  primary-container: '#7c3aed'
  on-primary-container: '#ede0ff'
  inverse-primary: '#d2bbff'
  secondary: '#006780'
  on-secondary: '#ffffff'
  secondary-container: '#76dcff'
  on-secondary-container: '#006077'
  tertiary: '#005a3d'
  on-tertiary: '#ffffff'
  tertiary-container: '#007551'
  on-tertiary-container: '#88fbc6'
  error: '#ba1a1a'
  on-error: '#ffffff'
  error-container: '#ffdad6'
  on-error-container: '#93000a'
  primary-fixed: '#eaddff'
  primary-fixed-dim: '#d2bbff'
  on-primary-fixed: '#25005a'
  on-primary-fixed-variant: '#5a00c6'
  secondary-fixed: '#b7eaff'
  secondary-fixed-dim: '#6cd3f7'
  on-secondary-fixed: '#001f28'
  on-secondary-fixed-variant: '#004e61'
  tertiary-fixed: '#85f8c4'
  tertiary-fixed-dim: '#68dba9'
  on-tertiary-fixed: '#002114'
  on-tertiary-fixed-variant: '#005137'
  background: '#faf8ff'
  on-background: '#131b2e'
  surface-variant: '#dae2fd'
typography:
  display-lg:
    fontFamily: Space Grotesk
    fontSize: 40px
    fontWeight: '700'
    lineHeight: 48px
    letterSpacing: -0.03em
  display-lg-mobile:
    fontFamily: Space Grotesk
    fontSize: 32px
    fontWeight: '700'
    lineHeight: 40px
    letterSpacing: -0.02em
  headline-lg:
    fontFamily: Space Grotesk
    fontSize: 28px
    fontWeight: '600'
    lineHeight: 36px
    letterSpacing: -0.02em
  headline-md:
    fontFamily: Space Grotesk
    fontSize: 22px
    fontWeight: '600'
    lineHeight: 28px
    letterSpacing: -0.015em
  headline-sm:
    fontFamily: Space Grotesk
    fontSize: 18px
    fontWeight: '600'
    lineHeight: 24px
    letterSpacing: -0.01em
  body-lg:
    fontFamily: Inter
    fontSize: 17px
    fontWeight: '400'
    lineHeight: 24px
    letterSpacing: -0.011em
  body-md:
    fontFamily: Inter
    fontSize: 15px
    fontWeight: '400'
    lineHeight: 22px
    letterSpacing: -0.009em
  body-sm:
    fontFamily: Inter
    fontSize: 13px
    fontWeight: '400'
    lineHeight: 18px
    letterSpacing: -0.006em
  label-lg:
    fontFamily: Inter
    fontSize: 14px
    fontWeight: '600'
    lineHeight: 18px
    letterSpacing: 0.01em
  label-md:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '500'
    lineHeight: 16px
    letterSpacing: 0.02em
  label-caps:
    fontFamily: Space Grotesk
    fontSize: 11px
    fontWeight: '700'
    lineHeight: 14px
    letterSpacing: 0.06em
rounded:
  sm: 0.25rem
  DEFAULT: 0.5rem
  md: 0.75rem
  lg: 1rem
  xl: 1.5rem
  full: 9999px
spacing:
  gutter: 1rem
  gutter-sm: 0.75rem
  margin: 1rem
  margin-md: 1.5rem
  margin-lg: 2rem
  space-xs: 0.25rem
  space-sm: 0.5rem
  space-md: 0.75rem
  space-lg: 1rem
  space-xl: 1.5rem
  space-2xl: 2rem
---

## Brand & Style

This design system translates the ethereal glow of atmospheric auroras into a hyper-refined, precision-engineered Apple iOS light experience. It balances pristine clarity with kinetic energy, merging the surgical discipline of Cupertino human interface guidelines with the magnetic vibrance of ionospheric lights.

The target audience comprises discerning knowledge workers, system-thinkers, and mobile creatives who demand high information density, instant visual orientation, and tactile polish. Every interface view evokes razor-sharp clarity, calm authority, and frictionless momentum.

The design movement combines **Contemporary Apple HIG Minimalism** with **Atmospheric Luminescence**:
- Pristine porcelain canvas planes that let content breathe.
- Hairline structural framing that avoids visual clutter.
- Chromatic energy restricted strictly to actionable moments, state indicators, and progress trajectories.

## Colors

The palette establishes high contrast between deep obsidian typography and porcelain surfaces, enlivened by jewel-toned aurora frequencies that meet WCAG AAA accessibility thresholds against white backdrops.

### Canvas & Neutral Hierarchy
- **Base Canvas:** `#F8FAFC` (Porcelain Slate) serves as the primary viewport environment.
- **Card / Raised Surfaces:** `#FFFFFF` (Pure White) provides crisp dimensional isolation.
- **Subtle / Pressed Surfaces:** `#F1F5F9` (Muted Mist) handles inset wells and track surfaces.
- **Borders & Dividers:** `#E2E8F0` defines razor-sharp hairline perimeter strokes; `#CBD5E1` indicates active focus boundaries.
- **Text Primary:** `#0F172A` (Deep Obsidian) provides definitive contrast for titles and inputs.
- **Text Secondary:** `#334155` (Slate Core) for continuous body content.
- **Text Muted / Placeholder:** `#64748B` (Cool Slate) for supporting metadata and secondary labels.

### Aurora Accents
- **Primary (Electric Iris):** `#7C3AED` drives core calls to action, active navigation, and key selection states.
- **Secondary (Luminous Cyan):** `#0891B2` denotes sync telemetry, active live streams, and secondary interactive paths.
- **Tertiary (Emerald Pulse):** `#059669` validates completed states, progress fulfillment, and stable health metrics.
- **Urgency (Coral Flare):** `#E11D48` signals overdue commitments, critical thresholds, and destructive confirmations.

## Typography

The typographic pairing balances geometric character with functional legibility. **Space Grotesk** serves as the display and headline voice, imparting a modern, architectural structure reminiscent of precision instrumentation. **Inter** handles running text, data-heavy lists, and interaction labels, matching iOS native system metrics for natural scanning.

### Hierarchy Guidelines
- **Display & Large Headlines:** Confine `display-lg` to primary workspace dashboards and milestone numbers. Always apply tight negative tracking to maintain crisp alignment.
- **Section & Segment Headers:** Use `headline-sm` or `label-caps` for table grouping titles and category caps, setting uppercase labels with tracking at `0.06em` to ensure clarity.
- **Body & Metadata:** Set all body text in `Inter` with optical kerning enabled. Numerical values in task managers and analytical widgets should leverage tabular figures (`tnum`) for consistent vertical rhythm.

## Layout & Spacing

The layout philosophy follows a responsive column grid calibrated to handheld touch targets and widescreen iPad split-views.

### Grid & Canvas Structure
- **Mobile Screen Boundary:** Outer margin defaults to `margin` (`1rem` / 16px) with an edge-to-edge canvas on iOS safe-area bounds. Modals and sheet presentations adopt 16px lateral inset cushions.
- **Tablet / Split View Boundary:** In expanded viewports, the margin steps up to `margin-md` (24px) or `margin-lg` (32px), with columns conforming to a flexible 6- or 12-column flow.
- **Baseline Metric Rhythm:** Built on an intentional 4px base increment (`space-xs` = 4px, `space-sm` = 8px, `space-md` = 12px, `space-lg` = 16px, `space-xl` = 24px). Standard touch targets maintain a rigid 44px minimum vertical envelope.

### Reflow Rules
- Grouped collections collapse into single-column card feeds on mobile viewports.
- Sidebars and split-detail inspectors translate to standard sliding bottom-sheets or side navigation stacks below 768px.

## Elevation & Depth

Visual hierarchy relies on crisp surface layering rather than heavy drop shadows, reinforcing the pure light ambiance.

### Elevation Architecture
1. **Layer 0 (Canvas):** Flat `#F8FAFC`. Base grounding plane.
2. **Layer 1 (Card Resting):** `#FFFFFF` surface accompanied by a hairline border (`1px solid #E2E8F0`) and an ambient, double-pass shadow:
   `box-shadow: 0 2px 8px -2px rgba(15, 23, 42, 0.04), 0 8px 24px -4px rgba(15, 23, 42, 0.06);`
3. **Layer 2 (Floating Controls / Overlays):** Modals, floating action bars, and segmented popovers utilize elevated physical projection:
   `box-shadow: 0 12px 32px -6px rgba(15, 23, 42, 0.08), 0 4px 12px -2px rgba(15, 23, 42, 0.04);`
4. **Layer 3 (Modals & Sheets):** System backdrops introduce an ultra-fine frosted overlay (`rgba(248, 250, 252, 0.8)` with `backdrop-filter: blur(20px)`), producing translucent native iOS glass depth without muddying contrast.

## Shapes

The geometric vocabulary honors the organic squircle philosophy native to iOS interfaces.

- **Base Radius (Roundedness 2):** Primary controls, input bars, standard lists, and interactive cells feature an 8px (`0.5rem`) corner radius.
- **Containers & Cards (`rounded-lg`):** Content cards, dialog wrappers, and grouped containers employ a 16px (`1rem`) corner radius.
- **Floating Modals & Sheets (`rounded-xl`):** Major sheet views use a 24px (`1.5rem`) curvature across their top margins.
- **Pill Exceptions:** Badges, chips, tags, and circular icon utility buttons strictly enforce full pill curvature (`9999px`) to maintain contrast against structural box content.

## Components

### Buttons
- **Primary Button:** Background in `#7C3AED` with `#FFFFFF` text. Height of 44px, 8px radius, horizontal padding of 20px (`space-lg`). Interactive active state scales slightly down (`transform: scale(0.98)`) and shifts background to `#6D28D9`.
- **Secondary Button:** Surface in `#FFFFFF` with a 1px border in `#E2E8F0` and `#0F172A` text. Hover/pressed state activates a wash of `#F1F5F9`.
- **Destructive Button:** Pale tint background of `rgba(225, 29, 72, 0.08)` paired with `#E11D48` text and a subtle border in `rgba(225, 29, 72, 0.2)`.

### Chips & Badges
- Pill-shaped (`roundedness: 9999px`), 24px height, padding of 4px 10px.
- **Iris Status:** `#F3E8FF` surface with `#7C3AED` text.
- **Cyan Signal:** `#ECFEFF` surface with `#0891B2` text.
- **Emerald Completed:** `#ECFDF5` surface with `#059669` text.
- **Coral Urgent:** `#FFF1F2` surface with `#E11D48` text.
- Typography: `label-caps` for system badges; `label-md` for filter chips.

### Form Inputs
- Height of 44px, `#FFFFFF` background, hairline 1px border in `#E2E8F0`, 8px radius.
- Focused state transitions the border to `#7C3AED` with an auxiliary outer ring of `0 0 0 3px rgba(124, 58, 237, 0.15)`. Text sits in `body-md` (`#0F172A`), with placeholder text in `#64748B`.

### Selection Controls
- **Switches:** Native 51x31mm iOS silhouette. Track off-state is `#E2E8F0`, switching to `#7C3AED` when active. The circular knob is pure `#FFFFFF` with an ambient resting drop shadow.
- **Checkboxes & Radios:** 20x20px dimension, 6px corner radius for checkboxes, full circle for radios. Selected state is filled `#7C3AED` housing a pure white check vector.

### Cards & Grouped Lists
- Pure white (`#FFFFFF`) surface with 16px corner radius, hairline 1px `#E2E8F0` border, and Layer 1 ambient shadow.
- Grouped list rows inside cards sit separated by inset hairline lines (`margin-left: 16px; border-bottom: 1px solid #F1F5F9`). Active list item presses trigger an instantaneous transition to `#F8FAFC`.
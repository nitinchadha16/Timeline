---
name: Obsidian Aurora
colors:
  surface: '#0f131c'
  surface-dim: '#0f131c'
  surface-bright: '#353942'
  surface-container-lowest: '#0a0e16'
  surface-container-low: '#181c24'
  surface-container: '#1c2028'
  surface-container-high: '#262a33'
  surface-container-highest: '#31353e'
  on-surface: '#dfe2ee'
  on-surface-variant: '#cbc3d7'
  inverse-surface: '#dfe2ee'
  inverse-on-surface: '#2c3039'
  outline: '#958ea0'
  outline-variant: '#494454'
  surface-tint: '#d0bcff'
  primary: '#d0bcff'
  on-primary: '#3c0091'
  primary-container: '#a078ff'
  on-primary-container: '#340080'
  inverse-primary: '#6d3bd7'
  secondary: '#4cd7f6'
  on-secondary: '#003640'
  secondary-container: '#03b5d3'
  on-secondary-container: '#00424e'
  tertiary: '#4edea3'
  on-tertiary: '#003824'
  tertiary-container: '#00a572'
  on-tertiary-container: '#00311f'
  error: '#ffb4ab'
  on-error: '#690005'
  error-container: '#93000a'
  on-error-container: '#ffdad6'
  primary-fixed: '#e9ddff'
  primary-fixed-dim: '#d0bcff'
  on-primary-fixed: '#23005c'
  on-primary-fixed-variant: '#5516be'
  secondary-fixed: '#acedff'
  secondary-fixed-dim: '#4cd7f6'
  on-secondary-fixed: '#001f26'
  on-secondary-fixed-variant: '#004e5c'
  tertiary-fixed: '#6ffbbe'
  tertiary-fixed-dim: '#4edea3'
  on-tertiary-fixed: '#002113'
  on-tertiary-fixed-variant: '#005236'
  background: '#0f131c'
  on-background: '#dfe2ee'
  surface-variant: '#31353e'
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
    lineHeight: 38px
    letterSpacing: -0.02em
  headline-lg:
    fontFamily: Space Grotesk
    fontSize: 28px
    fontWeight: '600'
    lineHeight: 34px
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
    fontFamily: Manrope
    fontSize: 16px
    fontWeight: '500'
    lineHeight: 24px
    letterSpacing: -0.01em
  body-md:
    fontFamily: Manrope
    fontSize: 14px
    fontWeight: '400'
    lineHeight: 20px
    letterSpacing: -0.005em
  body-sm:
    fontFamily: Manrope
    fontSize: 13px
    fontWeight: '400'
    lineHeight: 18px
    letterSpacing: 0em
  label-lg:
    fontFamily: Manrope
    fontSize: 14px
    fontWeight: '600'
    lineHeight: 18px
    letterSpacing: 0.01em
  label-md:
    fontFamily: Manrope
    fontSize: 12px
    fontWeight: '600'
    lineHeight: 16px
    letterSpacing: 0.02em
  label-sm:
    fontFamily: Manrope
    fontSize: 11px
    fontWeight: '700'
    lineHeight: 14px
    letterSpacing: 0.04em
  mono-metric:
    fontFamily: Space Grotesk
    fontSize: 14px
    fontWeight: '500'
    lineHeight: 16px
    letterSpacing: 0.02em
rounded:
  sm: 0.5rem
  DEFAULT: 1rem
  md: 1.5rem
  lg: 2rem
  xl: 3rem
  full: 9999px
spacing:
  gutter: 1rem
  gutter-sm: 0.75rem
  margin: 1.25rem
  margin-sm: 1rem
  space-xs: 0.25rem
  space-sm: 0.5rem
  space-md: 1rem
  space-lg: 1.5rem
  space-xl: 2rem
  space-2xl: 3rem
---

## Brand & Style

This design system delivers an elevated, executive-grade scheduling and temporal coordination environment designed specifically for iOS. It eschews the stark sterility of pure grayscale OLED dark modes in favor of atmospheric depth, invoking the cinematic quiet of a nocturnal observatory lit by deliberate, radiant energy. 

The aesthetic is an orchestrated hybrid of **Dark Minimalist Architecture** and **Tactile Glassmorphism**:
- **Atmosphere:** Deep obsidian and nocturnal slate substrates provide boundless visual space, allowing dense chronometric data to breathe.
- **Jewel-Tone Guidance:** Category taxonomy relies on vibrant, high-saturation chromatic signals (Violet, Cyan, Amber, Rose, Emerald) deployed sparingly as light-emitting directional nodes rather than decorative fills.
- **Materiality:** Layers behave like polished volcanic glass and micro-etched smoked acrylic. Structural hierarchy relies on progressive tonal shifts, hairline translucent borders, and soft directional blurs rather than heavy opaque walls.
- **Emotional Signature:** Precision, composed velocity, and tranquil focus. The user feels entirely in command of their time, navigating temporal landscapes through tactile, luminous affordances.

## Colors

The palette is engineered around an immersive dark hierarchy layered with spectral luminescent accents.

### Foundation & Surfaces
- **Canvas Base (`#0B0F17`):** The foundational obsidian canvas, carrying a subtle indigo cast that avoids the deadening effect of pure `#000000`.
- **Surface Elevation 1 (`#131A26`):** Primary card substrates, timeline tracks, and segmented rail controllers.
- **Surface Elevation 2 (`#1A2234`):** Interactive pills, active hover states, and raised floating widgets.
- **Surface Overlay (`#242F45`):** High-level transient popovers, context menus, and drag-and-drop proxies.

### Chromatic Jewel Accents (Contextual Categories)
- **Electric Violet (`#8B5CF6` - Primary):** Focus blocks, strategic initiatives, deep work cycles, and core system actions.
- **Radiant Cyan (`#06B6D4` - Secondary):** External meetings, communications, live temporal markers ("Now" needle), and synchronization points.
- **Emerald Glow (`#10B981` - Tertiary):** Completed tasks, health/wellness buffers, milestone achievements, and affirmed states.
- **Warm Amber (`#F59E0B`):** Urgent alerts, review states, high-priority travel transitions, and shifting deadlines.
- **Coral Rose (`#F43F5E`):** Critical deadlines, hard conflict overlaps, blocking dependencies, and cancellation actions.

### Functional Monochromes & Opacities
- **Text Primary:** `#F8FAFC` (High contrast, crisp legibility).
- **Text Secondary:** `#94A3B8` (Subordinate metadata, durations, timestamps).
- **Text Tertiary:** `#475569` (Inactive states, non-working timeline hours).
- **Glass Border Stroke:** `rgba(255, 255, 255, 0.08)` for dormant panels; `rgba(139, 92, 246, 0.3)` for focused/active elements.

## Typography

The typographic hierarchy pairs the structured, geometric attitude of **Space Grotesk** with the balanced, modern legibility of **Manrope**.

- **Display & Headlines (Space Grotesk):** Provides technological precision, sharp ink traps, and distinct numeric forms. Used for major view transitions, date headers, timeline numerals, and key analytical metrics.
- **Body & Controls (Manrope):** Chosen for its tall x-height and open apertures, ensuring effortless scanning across crowded calendar grids, timeline labels, and multi-line event briefs under low ambient light conditions.
- **Mono-Metric Usage:** Time-code stamps (e.g., `09:41 - 10:15`) rely on Space Grotesk with tabular figures (`tnum`) enabled to prevent spatial jitter during live scrubbing, scrubbing playback, or dynamic resizing.
- **Hierarchy Rules:** Never use all-caps for body text or large headlines. Restrict uppercase transformations strictly to `label-sm` category chips and timeline hour badges.

## Layout & Spacing

The layout is built upon an 8pt base grid tailored to native iOS human interface paradigms, with a 4pt sub-grid reserved for micro-spacing within pills, badges, and inline status indicators.

### Layout Geometry
- **Mobile (iOS Primary):** Single-column canvas framed with `margin` (20px / 1.25rem). Daily timelines operate on an asymmetrical layout: a 56px left rail for vertical hour markers, separated by an ultra-thin timeline axis, with an elastic container on the right for dynamic schedule blocks.
- **Tablet / Split Screen:** Converts to a 2-column or 3-column fluid workstation: multi-day agenda on the left (spanning fixed 360px), multi-lane vertical timeline in the center, and contextual inspector on the right.
- **Vertical Temporal Rhythm:** Hour blocks default to a 64px vertical height, scaling smoothly down to 48px in compact mode or up to 96px in granular 15-minute breakdown views.

### Padding and Insets
- Component containers must never clamp tightly around typography: schedule blocks maintain a minimum horizontal padding of `space-md` (16px) and vertical inset of `space-sm` (8px).
- Safe areas at the top (dynamic island/notch) and bottom (home indicator) receive automatic clearance with floating docked controls positioned `space-lg` above the bottom home boundary.

## Elevation & Depth

Visual depth is communicated without muddy opaque shadows. Instead, the design system implements **Radiant Smoked Layers** that simulate frosted glass over deep galactic slate.

### Tonal Architecture
1. **Base Layer (L0):** Solid `#0B0F17`. The unmoving nocturnal void.
2. **Backdrop & Grid Canvas (L1):** `#131A26` with hairline divider lines rendered in `rgba(255, 255, 255, 0.04)`.
3. **Resting Interactive Tiles (L2):** Smoked acrylic backing with `rgba(26, 34, 52, 0.75)` backdrop blur of `24px` (`UIBlurEffect.SystemThinMaterialDark`) and a 1px boundary stroke of `rgba(255, 255, 255, 0.08)`.
4. **Elevated Floating Cards / Sheets (L3):** `#1A2234` blended with a top-down inner specular highlight: a 1px gradient stroke running from `rgba(255, 255, 255, 0.15)` at the top edge down to `rgba(255, 255, 255, 0.02)` at the bottom edge.

### Luminescence and Ambient Glows
- Rather than standard drop shadows, high-priority blocks and active states emit a **Diffused Aurora Cast**: a shadow offset of `0px 8px`, blur radius of `24px`, with color derived directly from the event's category accent (e.g., Electric Violet `rgba(139, 92, 246, 0.22)` or Radiant Cyan `rgba(6, 182, 212, 0.20)`).
- The current time indicator ("Now" needle) features a pulsing laser head with an intense 6px core halo (`#06B6D4`) and a trailing 1px horizontal rule across the temporal grid.

## Shapes

The design system embraces an intentional **Pill-Centric Contour Paradigm** (Level 3), mirroring high-end hardware ergonomics and delivering a welcoming, fluid feel across tactile touch targets.

- **Buttons & Category Tags:** Fully continuous pill geometry (`rounded-full` / 9999px). Buttons feel like polished river stones.
- **Event Blocks & Timeline Cards:** Standardized with an outer radius of `1.25rem` (20px) to `1.5rem` (24px). Internal sub-elements (such as avatars, attendees, and action triggers) align to nested pill geometries (`rounded-lg` / 16px and `rounded-full`).
- **Sheet Presentations & Modals:** Top edges utilize a generous `2rem` (32px) squircle radius conforming strictly to Apple's continuous corner curvature (`cornerCurve = .continuous`).
- **Strict Visual Cohesion:** Sharp 90-degree corners are strictly prohibited across all visible UI layers. Everything presents an organic, machined softness.

## Components

### 1. Schedule Blocks (Timeline Cards)
- **Container:** Glassmorphic substrate with `rgba(19, 26, 38, 0.85)` fill, 16px blur, and a 1px border of `rgba(255, 255, 255, 0.07)`.
- **Accent Indicator:** A prominent 4px vertical pill anchor flush against the left edge, saturated with the category color (e.g., Electric Violet for Strategy, Emerald for Retrospective).
- **Typography:** `label-lg` title in `#F8FAFC`, accompanied by a `mono-metric` duration readout in the top right.
- **Interactions:** Tap initiates a spring scale-down to `0.98`; long-press detaches the card with an elevated Aurora Glow (`blur: 32px`, matching accent tint) and enables frictionless vertical drag-to-reschedule.

### 2. Action Buttons & Floating Triggers
- **Primary FAB (Quick Add):** Pill shape with a subtle gradient (`#8B5CF6` to `#7C3AED`), high-contrast white glyph, and an omnidirectional ambient violet glow.
- **Secondary / Filter Buttons:** Pill container, `rgba(26, 34, 52, 0.8)` background, hairline white border (`rgba(255, 255, 255, 0.1)`), and `label-md` Manrope text.
- **Icon Actions:** 44x44px minimum circular hit targets with centered 20px optical vector icons.

### 3. Chrono Chips & Category Selectors
- **Structure:** Pill-shaped inline badges with 6px vertical and 12px horizontal insets.
- **States:** 
  - *Inactive:* Transparent background with a `rgba(255, 255, 255, 0.08)` border and muted secondary text.
  - *Active:* Micro-fill tinted at 15% opacity of the associated jewel accent, bordered by a 1px solid stroke of that same jewel color, featuring an active 6px circular glowing node preceding the label.

### 4. Input Fields & Search Bars
- **Frame:** Height of 48px, rounded pill contour (9999px), filled with `#131A26`, inset with `16px` lateral padding.
- **Borders:** Resting state `1px solid rgba(255, 255, 255, 0.06)`; focus state morphs to `1.5px solid #8B5CF6` with a soft 8px violet illumination.
- **Placeholder:** Styled using `body-md` in `#475569`. Entered text illuminates cleanly in `#F8FAFC`.

### 5. Checkboxes, Radio Nodes, and Toggles
- **Radio / Selection Nodes:** Concentric pill or circular rings. Active state features a glowing jewel-tone fill with a solid white center dot.
- **Checkboxes (Task Integration):** 20x20px rounded squircle (`rounded: 6px`). Unchecked is a 1.5px outline in `#475569`; checked triggers a fluid spring fill of Emerald Glow (`#10B981`) with an engraved dark slate checkmark.
- **Switches (iOS Style):** 51x31px pill track in `#1A2234`. Activated state slides the thumb smoothly over an Electric Violet ground.

### 6. The "Now" Temporal Marker
- **Visuals:** A 10px circular pulsing jewel dot anchored to the exact minute on the time rail, casting a localized halo.
- **Needle:** A crisp 1.5px gradient hairline spanning the schedule grid: `#06B6D4` fading gracefully to `rgba(6, 182, 212, 0.05)` at the right screen boundary.
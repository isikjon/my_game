# Existing application design

## Platform and layout

Flutter application for landscape phones, tablets and desktop browsers. Keep
the current screens and navigation while fixing reliability and persistence.
Game boards and team lists must fit or scroll without clipping controls.

## Existing visual language

The bundled background is `assets/images/bg.webp`. Current screens use warm
brown text and controls (`#3A1800`, `#863C15`) and an orange primary action
(`#FA8723`). Retain the existing assets, spacing and rounded control shapes.

## Typography

The existing font stack starts with SF Pro Display and falls back to platform
sans-serif fonts. Keep labels readable and allow long team names and questions
to wrap or scroll within their current screen.

## Interaction and state

Disable duplicate submissions while a request is pending. Every network action
must terminate with success or a visible, actionable error. Recover room
membership and the authoritative game state after reconnecting. Preserve
entered team names and questions when a request fails.

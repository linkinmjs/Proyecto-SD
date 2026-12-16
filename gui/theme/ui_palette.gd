class_name UIPalette
extends RefCounted
## Single source of truth for the interface colors, fonts and sizes. The reasons behind them
## are in `docs/interfaz.md`.
## The menu theme (`gui/theme/main_theme.tres`) is generated from these values by `ThemeBuilder`:
## after changing anything here, run `gui/theme/build_theme.gd`.


# --- Menus: a city at dusk, seen from the street --------------------------------------------

## Neither black nor white anywhere: text on background stays around 12:1, which reads well
## and does not glare between the black boot screen and the level.
const BG := Color("#212427")
## Menus opened over a level
const SCRIM := Color(BG, 0.95)
## The pause menu keeps the frozen game in sight: dense behind the text, open on the right
const SCRIM_PAUSE_LEFT := Color(BG, 0.95)
const SCRIM_PAUSE_RIGHT := Color(BG, 0.6)

const SURFACE := Color("#2A2E32")
const SURFACE_ALT := Color("#32373B")
const SURFACE_PRESSED := Color("#3C4146")
const SURFACE_DISABLED := Color("#25282B")

const BORDER := Color("#41464B")
const BORDER_STRONG := Color("#676D73")

## Chalk
const TEXT := Color("#E2DFD6")
const TEXT_2 := Color("#A8AAA8")
const TEXT_DISABLED := Color("#74797D")

## A lit window. Only for what is alive: where you are, what is on, what is moving.
const ACCENT := Color("#E6AC5C")
const ACCENT_HOVER := Color("#F0C184")
const ACCENT_PRESSED := Color("#CC9243")
const ACCENT_SOFT := Color("#3F382C")

## Gold contacts of the memory card: the quiet relative of the accent, for amounts
const CONTACT := Color("#9C8455")
const CONTACT_OFF := Color("#3C4146")

## Masking tape and marker: what is written by hand, and the main action of a screen
const TAPE := Color("#CBC3AF")
const TAPE_HOVER := Color("#DAD3C1")
const TAPE_PRESSED := Color("#B4AC98")
const INK := Color("#2A2C30")

const DANGER := Color("#DE8A79")
const DANGER_SOFT := Color("#382B2C")
const DANGER_HOVER := Color("#483232")
const DANGER_BORDER := Color("#754842")

const SUCCESS := Color("#8DB58A")
const SHADOW := Color(0, 0, 0, 0.3)

const GRAPH_PITCH := Color("#E58672")
const GRAPH_ROLL := Color("#A3C78E")
const GRAPH_YAW := Color("#7FADD6")
const GRAPH_GRID := Color("#41464B")

## Sky behind the HUD preview of the options
const PREVIEW_SKY := Color("#566070")

## The drawing printed on the memory card
const CARD_SKY_TOP := Color("#31373C")
const CARD_SKY_BOTTOM := Color("#57524A")
const CARD_CITY_FAR := Color("#3B3D3D")
const CARD_CITY_NEAR := Color("#1E2123")
const CARD_WINDOW := Color("#2B2F31")

## Titles and menu entries
const FONT_TITLE := "res://assets/fonts/BarlowCondensed-SemiBold.ttf"
const FONT_REGULAR := "res://assets/fonts/Barlow-Medium.ttf"
const FONT_BOLD := "res://assets/fonts/Barlow-SemiBold.ttf"
## Only the key caps of the footer. Barlow has no arrows; this one does.
const FONT_MONO := "res://assets/fonts/RecursiveMonoLnrSt-Regular.otf"
## Marker on tape (see `TapeLabel`), never for options or instructions
const FONT_HAND := "res://assets/fonts/CoveredByYourGrace.ttf"

const RADIUS := 3
const RADIUS_PANEL := 4
## The cut corner of the memory card, on buttons and on panels
const CUT := 11
const CUT_PANEL := 30

## Every screen starts its content at the same corner. The left margin is also the room
## where the contact cursor moves.
const SCREEN_MARGIN_H := 128
const SCREEN_MARGIN_TOP := 72
const SCREEN_MARGIN_BOTTOM := 112


# --- In-flight HUD --------------------------------------------------------------------------
# Separate on purpose: restyling the menus must not change what is seen while playing.

const HUD_BOX := Color(0, 0, 0, 0.25)
const HUD_FONT_BOLD := "res://assets/fonts/RecursiveSansLnrSt-Bold.otf"
const HUD_FONT_MONO := "res://assets/fonts/RecursiveMonoLnrSt-Regular.otf"

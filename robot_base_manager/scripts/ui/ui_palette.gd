class_name UiPalette
extends RefCounted
## I colori del logo Robosawa e il loro ruolo nell'interfaccia.
## Il tema (RobosawaTheme) e i colori scritti nel codice partono tutti da qui.

# --- Colori del logo ---
const RED := Color(0.847, 0.180, 0.094)       ## il sole e la scritta (#d82e18)
const YELLOW := Color(0.925, 0.667, 0.067)    ## le corna e le strisce (#ecaa11)
const NAVY := Color(0.075, 0.180, 0.259)      ## la fascia della scritta (#132e42)
const INK := Color(0.043, 0.086, 0.125)       ## i contorni (#0b1620)
const CREAM := Color(0.937, 0.859, 0.741)     ## lo sfondo e i kana (#efdbbd)
const STEEL := Color(0.165, 0.341, 0.478)     ## l'elmo (#2a577a)

# --- Sfondo delle schermate ---
## Due prove: crema come lo sfondo del logo, o blu quasi nero. Per cambiare basta
## scegliere qui sotto e rilanciare tools/build_theme.gd; il testo appoggiato sullo
## sfondo si adatta da solo (vedi on_bg_text). Va aggiornato anche il colore di sfondo
## nelle Impostazioni progetto, che vale per l'editor e la schermata di avvio.
const DARK_BG := Color(0.047, 0.094, 0.141)
const CREAM_BG := CREAM
const BG := CREAM_BG

# --- Superfici ---
const PANEL := NAVY                               ## pannelli e finestre
const PANEL_DEEP := Color(0.055, 0.129, 0.192)    ## campi di testo, barre, menu a tendina
const RAISED := Color(0.106, 0.239, 0.345)        ## pulsanti
const RAISED_HOVER := Color(0.141, 0.314, 0.435)  ## pulsanti sotto il mouse
const BORDER := STEEL                             ## bordi
const BORDER_LIGHT := Color(0.231, 0.431, 0.588)  ## bordi sotto il mouse

# --- Testo ---
const TEXT := Color(0.941, 0.886, 0.784)          ## testo normale (crema)
const TEXT_ON_RED := Color(1.0, 0.957, 0.886)     ## testo sui pulsanti rossi
const MUTED := Color(0.576, 0.651, 0.714)         ## testo secondario
const DISABLED := Color(0.369, 0.451, 0.522)      ## pulsanti non disponibili
const ACCENT := YELLOW                            ## titoli di sezione, selezione

# --- Azioni ---
const ACTION := RED                               ## azione principale, allarme
const ACTION_DARK := Color(0.659, 0.137, 0.059)   ## azione principale premuta

# --- Significati (leggibili sul blu notte) ---
const DANGER := Color(1.0, 0.416, 0.302)          ## critico
const WARNING := Color(0.949, 0.714, 0.196)       ## attenzione
const GOOD := Color(0.549, 0.812, 0.388)          ## tutto bene
const INFO := Color(0.557, 0.773, 0.918)          ## informazione
const HIGHLIGHT := Color(0.965, 0.824, 0.478)     ## evidenziato nel registro

# --- Testo appoggiato direttamente su uno sfondo chiaro ---
const INK_TEXT := Color(0.078, 0.165, 0.227)      ## blu inchiostro (#142a3a)
const INK_MUTED := Color(0.306, 0.369, 0.420)     ## secondario (#4e5e6b)
const INK_ACCENT := Color(0.753, 0.157, 0.078)    ## titoli e spunte, rosso scuro (#c02814)


static func light_background() -> bool:
	return BG.get_luminance() > 0.5


## Colori del testo che sta direttamente sullo sfondo (fuori da pannelli e pulsanti).
static func on_bg_text() -> Color:
	return INK_TEXT if light_background() else TEXT


static func on_bg_muted() -> Color:
	return INK_MUTED if light_background() else MUTED


static func on_bg_accent() -> Color:
	return INK_ACCENT if light_background() else ACCENT


static func on_bg_danger() -> Color:
	return INK_ACCENT if light_background() else DANGER


## Un colore di gioco (per esempio quello della Tesi) reso leggibile sullo sfondo.
static func readable_on_bg(color: Color) -> Color:
	return color.darkened(0.5) if light_background() else color

# world_data.gd - Regioni della mappa del mondo (GDD §6.3)
# Ogni regione finanzia la base (Fondi a ciclo, meno il Panico; in tutto circa 20 a ciclo,
# quanto basta per gli stipendi di una base con il personale minimo in ogni stanza) e, se difesa con
# successo, dà un bonus (raddoppiato il 2026-12-26, con la metà degli scontri). "pos" dispone le schede come su un planisfero (colonna, riga).
class_name WorldData
extends RefCounted

const REGIONS := {
	"nord_america": { "name": "Nord America", "funding": 3, "bonus": { "fondi": 60 }, "pos": Vector2i(0, 0) },
	"europa": { "name": "Europa", "funding": 2.75, "bonus": { "leghe": 60 }, "pos": Vector2i(1, 0) },
	"asia": { "name": "Asia", "funding": 2.5, "bonus": { "leghe": 40, "dati": 20 }, "pos": Vector2i(2, 0) },
	"giappone": { "name": "Giappone", "funding": 2.5, "bonus": { "dati": 60 }, "pos": Vector2i(3, 0) },
	"sud_america": { "name": "Sud America", "funding": 2.25, "bonus": { "energia": 60 }, "pos": Vector2i(0, 1) },
	"africa": { "name": "Africa", "funding": 2, "bonus": { "energia": 40, "leghe": 20 }, "pos": Vector2i(1, 1) },
	"medio_oriente": { "name": "Medio Oriente", "funding": 2.5, "bonus": { "energia": 80 }, "pos": Vector2i(2, 1) },
	"oceania": { "name": "Oceania", "funding": 2.25, "bonus": { "fondi": 30, "dati": 30 }, "pos": Vector2i(3, 1) },
}

## Le regioni confinanti: fin lì la catapulta del Modulare lancia senza fatica (SupportShip.is_far)
const NEAR := {
	"nord_america": ["sud_america"], "sud_america": ["nord_america"],
	"europa": ["africa", "medio_oriente"], "africa": ["europa", "medio_oriente"], "medio_oriente": ["europa", "africa", "asia"],
	"asia": ["medio_oriente", "giappone", "oceania"], "giappone": ["asia", "oceania"], "oceania": ["asia", "giappone"],
}

const RESOURCE_ICONS := { "fondi": "💰", "leghe": "⚙️", "dati": "💾", "energia": "⚡" }


static func bonus_text(region_id: String) -> String:
	var parts: Array[String] = []
	var bonus: Dictionary = REGIONS[region_id]["bonus"]
	for res in bonus:
		parts.append("+%d%s" % [bonus[res], RESOURCE_ICONS[res]])
	return " ".join(parts)

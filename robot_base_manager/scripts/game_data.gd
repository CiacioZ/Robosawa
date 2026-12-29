# game_data.gd - Tesi energetiche, Biomi e Archetipi del Robot (GDD §1, §3)
class_name GameData
extends RefCounted

# I salvataggi memorizzano questi valori come interi: nuovi elementi sempre in coda
enum EnergyType { NUCLEARE, PSICOTRONICA, XENOBIOLOGIA, FOTONICA, QUANTISTICA, MAGNETICA }
enum BaseType { MONTAGNA, SOTTOMARINO, GEOFRONT, STAZIONE_SPAZIALE, FORTEZZA_ITINERANTE }
enum RobotArchetype {
	TITANO_SOLITARIO,    # 1 Pilota Asso, Robot pesante (Mazinga / Daitarn)
	SQUADRA_COMBINATA,   # 3-5 Piloti, Robot bilanciato (Voltron / Getter)
	MODULARE_MAGNETICO   # 1 Pilota + staff di lancio, Robot fragile ma versatile (Jeeg / Gaiking)
}

const ENERGY_NAMES := {
	EnergyType.NUCLEARE: "Fisica Nucleare",
	EnergyType.PSICOTRONICA: "Psicotronica",
	EnergyType.XENOBIOLOGIA: "Xeno-Biologia",
	EnergyType.FOTONICA: "Fotonica Solare",
	EnergyType.QUANTISTICA: "Quantistica",
	EnergyType.MAGNETICA: "Magnetica"
}

const ENERGY_DESCRIPTIONS := {
	EnergyType.NUCLEARE: "Produzione costante ad alta densità (+25% Energia), ma i Generatori producono Scorie: smaltiscile nel Deposito o rischi radiazioni e meltdown. Robot DPS: +25% danni.",
	EnergyType.PSICOTRONICA: "Energia e kW seguono la Sanità Mentale (50%-150%). Il reattore stressa il personale se mancano Bar (1 livello ogni 4 persone): a 90 di Stress arriva la follia. Robot evasivo (-20% danni subiti) con colpi critici da sincronia neurale.",
	EnergyType.XENOBIOLOGIA: "Reattore organico: i Generatori vanno nutriti di Biomassa, prodotta dalle Serre. Troppa Biomassa attira parassiti che infestano le stanze. Robot rigenerante: recupera il 5% degli HP a ogni turno di scontro col Boss.",
	EnergyType.FOTONICA: "Ciclo giorno/notte: Generatori al 200% di giorno e allo 0% di notte, servono Accumulatori (+20% in Stazione Spaziale). Robot con scudi: +30% Difesa in combattimento.",
	EnergyType.MAGNETICA: "Polarità: Generatori affiancati o in linea diretta di polo opposto (N–S) +25% ciascuno, dello stesso polo −25%. Il campo disturba le stanze affiancate ai Generatori e le tempeste invertono i poli. Robot: devia i colpi nella Sortita, Aggancio magnetico e Railgun.",
	EnergyType.QUANTISTICA: "Produzione e rete imprevedibili (50%-150% a ogni ciclo) e anomalie: stanze che si scambiano di posto, gravità invertita. Gli Stabilizzatori le riducono. Robot: +30% Velocità e Salto temporale."
}

# Colore della UI (GDD §1.1): Verde/Giallo, Viola/Neon, Rosso/Organico, Ciano/Bianco, Nero/Glitch
const ENERGY_COLORS := {
	EnergyType.NUCLEARE: Color(0.62, 0.85, 0.2),
	EnergyType.PSICOTRONICA: Color(0.72, 0.35, 0.95),
	EnergyType.XENOBIOLOGIA: Color(0.85, 0.22, 0.25),
	EnergyType.FOTONICA: Color(0.35, 0.9, 0.95),
	EnergyType.QUANTISTICA: Color(0.55, 0.55, 0.6),
	EnergyType.MAGNETICA: Color(0.3, 0.45, 1.0)
}

const BASE_NAMES := {
	BaseType.MONTAGNA: "Montagna",
	BaseType.SOTTOMARINO: "Sottomarino",
	BaseType.GEOFRONT: "Geo-Front (Sotterraneo)",
	BaseType.STAZIONE_SPAZIALE: "Stazione Spaziale",
	BaseType.FORTEZZA_ITINERANTE: "Fortezza Itinerante"
}

const BASE_DESCRIPTIONS := {
	BaseType.MONTAGNA: "Difesa alta: -30% danni quando il nemico colpisce la base.",
	BaseType.SOTTOMARINO: "Raffreddamento: +15% Energia. Corrosione: i Manutentori riparano più lentamente (-40%).",
	BaseType.GEOFRONT: "Bilanciato: nessun bonus né malus.",
	BaseType.STAZIONE_SPAZIALE: "+20% Energia con la Tesi Fotonica. Pareti fragili: +25% danni quando il nemico colpisce la base.",
	BaseType.FORTEZZA_ITINERANTE: "Griglia fissa e piccola (14 × 5): al massimo 15 stanze, più corridoi e scale. Può spostarsi sulla mappa del mondo."
}

const ARCHETYPE_NAMES := {
	RobotArchetype.TITANO_SOLITARIO: "Titano Solitario",
	RobotArchetype.SQUADRA_COMBINATA: "Squadra Combinata",
	RobotArchetype.MODULARE_MAGNETICO: "Modulare Magnetico"
}

const ARCHETYPE_DESCRIPTIONS := {
	RobotArchetype.TITANO_SOLITARIO: "1 Pilota Asso. Robot pesante e resistente. Vuole un Hangar grande e uno per la navicella.",
	RobotArchetype.SQUADRA_COMBINATA: "3-5 Piloti. Robot bilanciato: più piloti, più navicelle nella Sortita. Un hangar piccolo per ogni navicella, nessuno per il Robot.",
	RobotArchetype.MODULARE_MAGNETICO: "1 Pilota + 2 Tecnici Hangar per il lancio dei componenti. Robot fragile ma veloce. Gli basta un hangar piccolo."
}

## Piloti richiesti. Per la Squadra Combinata è il valore predefinito: il giocatore
## sceglie tra SQUADRA_PILOTS_MIN e SQUADRA_PILOTS_MAX (RobotData.pilot_slots).
const ARCHETYPE_PILOTS := {
	RobotArchetype.TITANO_SOLITARIO: 1,
	RobotArchetype.SQUADRA_COMBINATA: 3,
	RobotArchetype.MODULARE_MAGNETICO: 1
}
const SQUADRA_PILOTS_MIN := 3
const SQUADRA_PILOTS_MAX := 5

## Tecnici Hangar assegnati all'Hangar necessari per lanciare il Robot
const ARCHETYPE_SUPPORT := {
	RobotArchetype.TITANO_SOLITARIO: 0,
	RobotArchetype.SQUADRA_COMBINATA: 0,
	RobotArchetype.MODULARE_MAGNETICO: 2
}

## Statistiche iniziali del Robot: [attacco, difesa, velocità, HP]
const ARCHETYPE_STATS := {
	RobotArchetype.TITANO_SOLITARIO: [6, 6, 3, 130],
	RobotArchetype.SQUADRA_COMBINATA: [5, 5, 5, 100],
	RobotArchetype.MODULARE_MAGNETICO: [6, 4, 7, 85]
}

## Stanza indispensabile di una Tesi: si parte con le Leghe per costruirla
## e il tutorial chiede di farlo. Le Tesi senza voce non ne hanno una.
const THESIS_ROOMS := {
	EnergyType.FOTONICA: RoomData.RoomType.ACCUMULATORE,
	EnergyType.NUCLEARE: RoomData.RoomType.DEPOSITO_SCORIE,
	EnergyType.XENOBIOLOGIA: RoomData.RoomType.SERRA,
	EnergyType.PSICOTRONICA: RoomData.RoomType.BAR,
	EnergyType.QUANTISTICA: RoomData.RoomType.STABILIZZATORE
}

# --- Effetti di Tesi e Bioma (GDD §1.1-1.2, solo effetti base) ---

const FORTEZZA_MAX_ROOMS := 15


# Fotonica (GDD §1.1): ciclo giorno/notte in cicli di produzione (5 s): 1 minuto ciascuno
const DAY_CYCLES := 12
const NIGHT_CYCLES := 12
const FOTONICA_DAY := 2.0
const FOTONICA_NIGHT := 0.0
const FOTONICA_MIRRORS_NIGHT := 0.25   # con gli Specchi orbitali


## Moltiplicatore di produzione dell'Energia per la Tesi (escluse le parti casuali).
## is_day conta solo per la Fotonica: 200% di giorno, 0% di notte (25% con gli Specchi
## orbitali: lo dice chi chiama, questa classe non deve dipendere dallo stato della partita
## perché il simulatore la carica prima degli autoload).
static func thesis_energy_multiplier(energy: EnergyType, sanita: int, is_day: bool = true, mirrors: bool = false) -> float:
	match energy:
		EnergyType.FOTONICA:
			if is_day:
				return FOTONICA_DAY
			return FOTONICA_MIRRORS_NIGHT if mirrors else FOTONICA_NIGHT
		EnergyType.NUCLEARE:
			return 1.25
		EnergyType.PSICOTRONICA:
			return 0.5 + sanita / 100.0
	return 1.0


## Moltiplicatore di produzione dell'Energia per il Bioma.
static func biome_energy_multiplier(base: BaseType, energy: EnergyType) -> float:
	match base:
		BaseType.SOTTOMARINO:
			return 1.15
		BaseType.STAZIONE_SPAZIALE:
			return 1.2 if energy == EnergyType.FOTONICA else 1.0
	return 1.0


## Moltiplicatore dei danni inflitti alla base dall'attacco nemico.
static func base_damage_multiplier(base: BaseType) -> float:
	match base:
		BaseType.MONTAGNA:
			return 0.7
		BaseType.STAZIONE_SPAZIALE:
			return 1.25
	return 1.0


## Moltiplicatore della velocità di riparazione dei Manutentori.
static func repair_multiplier(base: BaseType) -> float:
	return 0.6 if base == BaseType.SOTTOMARINO else 1.0


## Moltiplicatore del costo di scavo (Montagna: orizzontale basso, verticale alto).
static func dig_multiplier(base: BaseType, vertical: bool) -> float:
	if base == BaseType.MONTAGNA:
		return 2.0 if vertical else 0.5
	return 1.0


## Numero massimo di stanze (-1 = nessun limite).
static func max_rooms(base: BaseType) -> int:
	return FORTEZZA_MAX_ROOMS if base == BaseType.FORTEZZA_ITINERANTE else -1

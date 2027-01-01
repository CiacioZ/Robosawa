# base_view.gd - Vista principale della base con tutti i manager collegati
# Req 5.9, 5.20, 6.8, 8.1-8.5
extends Control

const ShooterScene := preload("res://scenes/combat/combat_phase_shooter.tscn")
const DockingScene := preload("res://scenes/combat/combat_phase_docking.tscn")
const RobotScene := preload("res://scenes/combat/combat_phase_robot.tscn")

const BUILD_TYPES := {
	"site": RoomData.RoomType.CANTIERE,
	"armory": RoomData.RoomType.ARMERIA,
	"store": RoomData.RoomType.MAGAZZINO,
	"cell": RoomData.RoomType.CELLA,
	"studio": RoomData.RoomType.SALA_TRASMISSIONI,
	"canteen": RoomData.RoomType.MENSA,
	"lab": RoomData.RoomType.LABORATORIO,
	"generator": RoomData.RoomType.GENERATORE,
	"hangar": RoomData.RoomType.HANGAR,
	"ship_hangar": RoomData.RoomType.HANGAR_NAVICELLA,
	"support_hangar": RoomData.RoomType.HANGAR_SUPPORTO,
	"quarters": RoomData.RoomType.ALLOGGI,
	"workshop": RoomData.RoomType.OFFICINA,
	"foundry": RoomData.RoomType.FONDERIA,
	"radar": RoomData.RoomType.RADAR,
	"guardhouse": RoomData.RoomType.GUARDIOLA,
	"bar": RoomData.RoomType.BAR,
	"infirmary": RoomData.RoomType.INFERMERIA,
	"battery": RoomData.RoomType.ACCUMULATORE,
	"waste": RoomData.RoomType.DEPOSITO_SCORIE,
	"greenhouse": RoomData.RoomType.SERRA,
	"stabilizer": RoomData.RoomType.STABILIZZATORE,
	"training": RoomData.RoomType.ADDESTRAMENTO,
	"library": RoomData.RoomType.BIBLIOTECA,
	"game_room": RoomData.RoomType.SALA_GIOCHI,
	"zen_garden": RoomData.RoomType.GIARDINO_ZEN
}

# Manager (nodi figli)
var base_manager: BaseManager
var resource_manager: ResourceManager
var staff_manager: StaffManager
var combat_manager: CombatManager
var harmony_manager: HarmonyManager
var sanity_manager: SanityManager
var power_manager: PowerManager
var wellbeing_manager: WellbeingManager
var nuclear_manager: NuclearManager
var magnetic_manager: MagneticManager
var xeno_manager: XenoManager
var psychic_manager: PsychicManager
var quantum_manager: QuantumManager
var biome_manager: BiomeManager
var relations_manager: RelationsManager
var loyalty_manager: LoyaltyManager
var staff_events_manager: StaffEventsManager
var trauma_manager: TraumaManager
var shift_manager: ShiftManager
var research_manager: ResearchManager
var world_manager: WorldManager
## Evita che il controllo della struttura, che può cambiare le stanze, si richiami da solo
var _checking_structure := false
var damage_manager: DamageManager
var raid_manager: RaidManager
var patrol_manager: PatrolManager
var walk_manager: WalkManager
var save_manager: SaveManager
var tutorial_manager: TutorialManager
var advisor: AdvisorManager
var manual: ManualPanel
var schedule_panel: SchedulePanel
var spotlight: Spotlight
var error_handler: ErrorHandler

var _selected_room_id: int = -1
## Persona di cui si sta scegliendo la stanza sulla mappa (null se nessuna)
var _assigning: StaffData = null
var _fought_in := ""           # regione dell'ultimo scontro, per il resoconto
## Spazio della mappa all'ultimo adattamento dello zoom
var _map_size := Vector2.ZERO
## Ultimo stato della rete calcolato dal PowerManager (carico, capacità, blackout)
var _last_grid_report: Dictionary = {}
## File del salvataggio automatico (GameState.save_slot; "" = non si salva, come nei test
## e nel simulatore). La partita si salva da sola: dopo ogni evento (al più ogni
## AUTOSAVE_CHECK_SECONDS), ogni AUTOSAVE_EVERY_CYCLES cicli, subito prima del lancio,
## tornando al menu e chiudendo la finestra; mai durante un combattimento.
var save_path: String = ""
const AUTOSAVE_CHECK_SECONDS := 2.0
const AUTOSAVE_EVERY_CYCLES := 6       # 30 s di gioco
const MENU_SCENE := "res://scenes/main_menu.tscn"
const SETUP_SCENE := "res://scenes/setup_screen.tscn"
var _autosave_dirty := false
## Cambio di scena (i test lo sostituiscono per restare nella scena di prova)
var scene_changer := Callable()
var _cycles_since_autosave := 0
## Partita finita (vittoria o Game Over): il salvataggio è stato eliminato
var _game_finished := false
var _combat_view: Control
## Resoconto di fine scontro, sopra l'ultima scena del combattimento
var fight_report: FightReport
var assault_panel: AssaultPanel      # con che cosa si parte per l'assalto finale
var city_choice: CityChoicePanel     # quale città difendere, quando ne attaccano due
var _closing_view: Control
var _pending_story := []       # scena di trama da mostrare chiuso il resoconto
## Il Robot era danneggiato nell'ultimo ciclo: serve per annunciare la riparazione finita
var _robot_was_damaged := false
## Pausa tattica: il tempo della base è fermo, ma si può continuare a dare ordini
var time_paused := false
var log_panel: LogPanel
## Eventi scritti nel registro dall'ultima volta che è stato aperto
var _log_unread := 0

@onready var section_view: SectionView = %Section
@onready var info_label := %InfoLabel
@onready var upgrade_button := %UpgradeButton
@onready var corridor_button := %CorridorButton
@onready var stairs_button := %StairsButton
@onready var elevator_button := %ElevatorButton
@onready var remove_link_button := %RemoveLinkButton
@onready var door_button := %DoorButton
@onready var turret_button := %TurretButton
@onready var connect_button := %ConnectButton
@onready var tube_button := %TubeButton
@onready var restore_button := %RestoreButton
@onready var power_toggle_button := %PowerToggleButton
@onready var polarity_button := %PolarityButton
@onready var pest_control_button := %PestControlButton
@onready var pump_button := %PumpButton
@onready var demolish_button := %DemolishButton
@onready var demolish_confirm := %DemolishConfirm
@onready var event_panel := %EventOverlay
@onready var trauma_confirm := %TraumaConfirm
@onready var research_overlay := %ResearchOverlay
@onready var research_panel := %ResearchPanel
@onready var map_overlay := %MapOverlay
@onready var map_panel := %MapPanel
@onready var story_overlay := %StoryOverlay
@onready var story_title := %StoryTitle
@onready var story_text := %StoryText
@onready var story_choices := %StoryChoices
@onready var event_title := %EventTitle
@onready var event_text := %EventText
@onready var event_choices := %EventChoices
@onready var grid_label := %GridLabel
@onready var hangar_priority_check := %HangarPriorityCheck
@onready var waste_label := %WasteLabel
@onready var dispose_button := %DisposeButton
@onready var staff_panel := %StaffPanel
@onready var robot_panel := %RobotPanel
# Plancia (2026-11-21): la mappa occupa tutto lo spazio; Costruisci, Personale, Robot e
# Rete si aprono a comando dai pulsanti sopra la mappa (il Robot anche da solo quando c'è
# un attacco) e cliccando una stanza compare il riquadro con i dettagli.
@onready var build_toggle: Button = %BuildToggle
@onready var staff_toggle: Button = %StaffToggle
@onready var robot_toggle: Button = %RobotToggle
@onready var power_toggle: Button = %PowerToggle
@onready var right_drawer: Control = %RightDrawer
@onready var room_box: Control = %RoomBox
@onready var room_title: Label = %RoomTitle
@onready var status_box: Control = %StatusBox
## Pannello aperto nel cassetto di destra: "", "build", "robot" o "power"
var right_panel := ""
## L'attacco in corso ha già aperto da solo il pannello del Robot
var _alarm_opened := false
var _final_opened := false     # il pannello del Robot si è già aperto per l'assalto finale
@onready var error_label := %ErrorLabel
@onready var tutorial_panel: GuidePanel = %TutorialPanel
@onready var tutorial_label: Label = tutorial_panel.what
@onready var hud := $HUD
@onready var quit_confirm := %QuitConfirm
@onready var game_over_dialog := %GameOverDialog


func _ready() -> void:
	%Toolbar.theme = RobosawaTheme.on_background()   # «Zoom» sta sullo sfondo
	save_path = GameState.save_slot
	if FinalAssault.is_ours():
		WorldManager.call_off()      # salvata un attimo prima di partire: si decide di nuovo
	_init_managers()
	_connect_signals()
	_start_autosave()
	_setup_board()
	# Con l'interfaccia ingrandita la barra in alto può andare su due righe:
	# le colonne partono sotto di lei
	hud.resized.connect(_fit_below_hud)
	_fit_below_hud()
	%Toolbar.minimum_size_changed.connect(_fit_toolbar, CONNECT_DEFERRED)
	%Toolbar.resized.connect(_fit_toolbar, CONNECT_DEFERRED)

	%BuildPanel/Grid/BuildSite.pressed.connect(func(): _build_room("site"))
	%BuildPanel/Grid/BuildLab.pressed.connect(func(): _build_room("lab"))
	%BuildPanel/Grid/BuildGenerator.pressed.connect(func(): _build_room("generator"))
	%BuildPanel/Grid/BuildHangar.pressed.connect(func(): _build_room("hangar"))
	# L'Hangar grande serve solo al Titano: gli altri Robot si formano in volo
	%BuildPanel/Grid/BuildHangar.visible = LaunchBays.needs_robot_hangar()
	%BuildPanel/Grid/BuildShipHangar.pressed.connect(func(): _build_room("ship_hangar"))
	%BuildPanel/Grid/BuildSupportHangar.pressed.connect(func(): _build_room("support_hangar"))
	%BuildPanel/Grid/BuildQuarters.pressed.connect(func(): _build_room("quarters"))
	%BuildPanel/Grid/BuildWorkshop.pressed.connect(func(): _build_room("workshop"))
	%BuildPanel/Grid/BuildFoundry.pressed.connect(func(): _build_room("foundry"))
	%BuildPanel/Grid/BuildRadar.pressed.connect(func(): _build_room("radar"))
	%BuildPanel/Grid/BuildGuardhouse.pressed.connect(func(): _build_room("guardhouse"))
	%BuildPanel/Grid/BuildTraining.pressed.connect(func(): _build_room("training"))
	%BuildPanel/Grid/BuildArmory.pressed.connect(func(): _build_room("armory"))
	%BuildPanel/Grid/BuildStore.pressed.connect(func(): _build_room("store"))
	%BuildPanel/Grid/BuildCell.pressed.connect(func(): _build_room("cell"))
	%BuildPanel/Grid/BuildStudio.pressed.connect(func(): _build_room("studio"))
	%BuildPanel/Grid/BuildCanteen.pressed.connect(func(): _build_room("canteen"))
	%BuildPanel/Grid/BuildBar.pressed.connect(func(): _build_room("bar"))
	%BuildPanel/Grid/BuildInfirmary.pressed.connect(func(): _build_room("infirmary"))
	%BuildPanel/Grid/BuildBattery.pressed.connect(func(): _build_room("battery"))
	%BuildPanel/Grid/BuildWaste.pressed.connect(func(): _build_room("waste"))
	%BuildPanel/Grid/BuildWaste.visible = GameState.energy_type == GameData.EnergyType.NUCLEARE
	dispose_button.pressed.connect(_on_emergency_disposal)
	for amount in [10, 50]:
		var buy := Button.new()
		buy.text = "🛒 Compra %d⚙️ (%d💰)" % [amount, amount * BaseManager.MARKET_RATE]
		buy.tooltip_text = "Mercato: Leghe in cambio di Fondi, %d💰 per Lega" % BaseManager.MARKET_RATE
		buy.pressed.connect(func():
			if error_handler.check_build_resources(amount * BaseManager.MARKET_RATE, "fondi"):
				base_manager.buy_alloys(amount))
		%MarketBox.add_child(buy)
	for offer in [["leghe", 50, "⚙️", BaseManager.SELL_ALLOYS_RATE], ["energia", 250, "⚡", BaseManager.SELL_ENERGY_RATE],
			["dati", 100, "💾", BaseManager.SELL_DATA_RATE]]:
		var sell := Button.new()
		sell.text = "💱 Vendi %d%s (+%d💰)" % [offer[1], offer[2], offer[1] / offer[3]]
		sell.tooltip_text = "Mercato: %d%s per un Fondo" % [offer[3], offer[2]]
		sell.pressed.connect(func():
			if error_handler.check_build_resources(offer[1], offer[0]):
				base_manager.sell(offer[0], offer[1]))
		%MarketBox.add_child(sell)
	polarity_button.pressed.connect(_on_flip_polarity)
	pest_control_button.pressed.connect(_on_pest_control)
	pump_button.pressed.connect(_on_pump)
	part_button.name = "PartButton"
	part_button.pressed.connect(_on_use_part)
	info_label.get_parent().add_child(part_button)      # in cima: con l'allarme che suona non si va a cercarlo
	info_label.get_parent().move_child(part_button, 0)
	demolish_button.pressed.connect(_on_demolish)
	demolish_confirm.confirmed.connect(_on_demolish_confirmed)
	%BuildPanel/Grid/BuildGreenhouse.pressed.connect(func(): _build_room("greenhouse"))
	%BuildPanel/Grid/BuildGreenhouse.visible = XenoManager.is_active()
	%BuildPanel/Grid/BuildStabilizer.pressed.connect(func(): _build_room("stabilizer"))
	%BuildPanel/Grid/BuildLibrary.pressed.connect(func(): _build_room("library"))
	%BuildPanel/Grid/BuildGameRoom.pressed.connect(func(): _build_room("game_room"))
	%BuildPanel/Grid/BuildZenGarden.pressed.connect(func(): _build_room("zen_garden"))
	%BuildPanel/Grid/BuildStabilizer.visible = QuantumManager.is_active()
	upgrade_button.pressed.connect(_on_upgrade_room)
	# La rete: si sceglie che cosa disegnare, poi si trascina sulla mappa
	for kind in _LINK_BUTTONS:
		var button: Button = get(_LINK_BUTTONS[kind])
		button.pressed.connect(_start_drawing.bind(kind))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if kind in Defenses.NAMES:
			button.text += "\n%s" % Defenses.cost_text(kind)
		elif BaseLayout.PASSAGE_COST.has(kind):
			button.text += "\n%d⚙️ a casella" % BaseLayout.PASSAGE_COST[kind]
		else:
			button.text += "\nrende il %d%%" % roundi(BaseLayout.PASSAGE_REFUND * 100)
	_make_link_bar()
	_make_power_board()
	# Il tubo pneumatico invece unisce due stanze: si preme e si clicca l'altra
	tube_button.toggled.connect(func(on):
		if on:
			_stop_building()
			_show_error("Clicca la stanza da collegare con il tubo pneumatico"))
	restore_button.pressed.connect(_on_restore_links)
	%ZoomOutButton.pressed.connect(section_view.zoom_out)
	%ZoomInButton.pressed.connect(section_view.zoom_in)
	%ZoomResetButton.pressed.connect(func(): section_view.set_zoom(1.0))
	%ZoomFitButton.pressed.connect(func(): section_view.fit_to(%RoomScroll.size))
	section_view.room_clicked.connect(_on_room_selected)
	section_view.cell_clicked.connect(func(cell): _place_room(section_view.placing_type, cell))
	section_view.placing_cancelled.connect(func():
		if section_view.electric:
			power_board.use("")
			return
		var had_bar := link_bar.visible
		_stop_building()
		_show_error("" if had_bar else "Costruzione annullata"))
	section_view.line_drawn.connect(_on_line_drawn)
	section_view.is_covered = func() -> bool:
		return _combat_view != null or _closing_view != null or map_overlay.visible or research_overlay.visible \
			or story_overlay.visible or manual.visible or schedule_panel.visible or assault_panel.is_open() or city_choice.is_open()
	for button_name in _BUILD_BUTTONS:
		_dress_build_card(%BuildPanel.get_node("Grid/" + button_name), BUILD_TYPES[_BUILD_BUTTONS[button_name]])
	power_toggle_button.pressed.connect(_on_power_toggle)
	hangar_priority_check.button_pressed = GameState.hangar_priority
	hangar_priority_check.toggled.connect(func(on):
		GameState.hangar_priority = on
		_refresh_ui()
	)
	tutorial_panel.skip.pressed.connect(func():
		if tutorial_manager.is_complete():
			UiSettings.set_advice(false)
			advisor.dismiss()
			_show_error("Niente più consigli (si riaccendono dalle Opzioni)")
			return
		tutorial_manager.skip()
		_show_error("Tutorial saltato")
	)
	tutorial_panel.ok.pressed.connect(_on_guide_ok)
	tutorial_panel.more.pressed.connect(func(): _open_manual(tutorial_panel.page))
	_refresh_ui()

	tutorial_panel.visible = not GameState.tutorial_completed
	_update_tutorial_panel()
	tutorial_manager.start()
	# La scena d'apertura, solo per le partite avviate dalla schermata iniziale (o quelle di prova)
	if GameState.story.get("intro_pending", false):
		GameState.story["intro_pending"] = false
		if StoryManager.act() == 3:
			# Si sceglie la sorte del rivale, o si è già davanti al varco
			_play_story_scene.call_deferred("machine_ready" if FinalProject.is_ready() else "duel_won", true)
		else:
			_show_scene.call_deferred("intro")

	# La chiusura della finestra passa da request_quit(): salva ed esce (durante un
	# combattimento chiede conferma, perché lo scontro in corso non si può salvare)
	get_tree().set_auto_accept_quit(false)
	quit_confirm.ok_button_text = "Esci"
	quit_confirm.confirmed.connect(func(): get_tree().quit())
	# Prima partita su questo file: si salva subito, così compare tra le partite da caricare
	if save_path != "" and not FileAccess.file_exists(save_path):
		save_game()


## La scheda di una stanza da costruire: uno sguardo dentro, il nome e il costo; quanto è
## grande sta nel suggerimento, insieme a quello che fa.
func _dress_build_card(card: Button, type: RoomData.RoomType) -> void:
	card.theme_type_variation = RobosawaTheme.CARD_BUTTON
	card.text = "%s\n%s" % [SectionView._room_name(type), RoomData.cost_text(type)]
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.clip_text = true
	var room_size := "%d %s%s" % [RoomData.width_of(type), "casella" if RoomData.width_of(type) == 1 else "caselle",
		" × %d piani" % RoomData.height_of(type) if RoomData.height_of(type) > 1 else ""]
	card.tooltip_text = "%s — %s, %s%s" % [SectionView._room_name(type), RoomData.cost_text(type), room_size,
		"\n" + card.tooltip_text if card.tooltip_text != "" else ""]
	var picture := UiBits.room_view(type)
	card.add_child(picture)
	picture.set_anchors_preset(Control.PRESET_CENTER_TOP)
	picture.offset_left = -UiBits.ROOM_VIEW.x / 2.0
	picture.offset_right = UiBits.ROOM_VIEW.x / 2.0
	picture.offset_top = 7.0
	picture.offset_bottom = 7.0 + UiBits.ROOM_VIEW.y


func _exit_tree() -> void:
	get_tree().set_auto_accept_quit(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		request_quit()


## Chiusura della finestra: salva ed esce. Durante un combattimento chiede conferma:
## la partita riprenderà dal salvataggio fatto subito prima del lancio.
func request_quit() -> void:
	if _combat_view != null and not _game_finished:
		quit_confirm.dialog_text = "Sei in pieno combattimento e lo scontro non si può salvare.\nSe esci, la partita riprenderà da subito prima del lancio."
		quit_confirm.popup_centered()
		return
	save_game()
	get_tree().quit()


## Pulsante Menu: salva e torna al menu principale (non durante un combattimento).
func return_to_menu() -> void:
	if _combat_view != null and not _game_finished:
		_refuse("Durante un combattimento non puoi tornare al menu: finisci prima lo scontro")
		return
	save_game()
	get_tree().paused = false
	_go_to(MENU_SCENE)


func _go_to(scene: String) -> void:
	if scene_changer.is_valid():
		scene_changer.call(scene)
	else:
		get_tree().change_scene_to_file(scene)


func _init_managers() -> void:
	base_manager = BaseManager.new()
	base_manager.name = "BaseManager"
	add_child(base_manager)

	resource_manager = ResourceManager.new()
	resource_manager.name = "ResourceManager"
	add_child(resource_manager)

	staff_manager = StaffManager.new()
	staff_manager.name = "StaffManager"
	add_child(staff_manager)

	harmony_manager = HarmonyManager.new()
	harmony_manager.name = "HarmonyManager"
	add_child(harmony_manager)

	sanity_manager = SanityManager.new()
	sanity_manager.name = "SanityManager"
	add_child(sanity_manager)

	wellbeing_manager = WellbeingManager.new()
	wellbeing_manager.name = "WellbeingManager"
	add_child(wellbeing_manager)

	nuclear_manager = NuclearManager.new()
	nuclear_manager.name = "NuclearManager"
	add_child(nuclear_manager)

	loyalty_manager = LoyaltyManager.new()
	loyalty_manager.name = "LoyaltyManager"
	add_child(loyalty_manager)

	world_manager = WorldManager.new()
	world_manager.name = "WorldManager"
	add_child(world_manager)

	research_manager = ResearchManager.new()
	research_manager.name = "ResearchManager"
	add_child(research_manager)

	trauma_manager = TraumaManager.new()
	trauma_manager.name = "TraumaManager"
	add_child(trauma_manager)

	shift_manager = ShiftManager.new()
	shift_manager.name = "ShiftManager"
	add_child(shift_manager)

	staff_events_manager = StaffEventsManager.new()
	staff_events_manager.name = "StaffEventsManager"
	add_child(staff_events_manager)

	relations_manager = RelationsManager.new()
	relations_manager.name = "RelationsManager"
	add_child(relations_manager)

	biome_manager = BiomeManager.new()
	biome_manager.name = "BiomeManager"
	add_child(biome_manager)

	quantum_manager = QuantumManager.new()
	quantum_manager.name = "QuantumManager"
	add_child(quantum_manager)

	psychic_manager = PsychicManager.new()
	psychic_manager.name = "PsychicManager"
	add_child(psychic_manager)

	xeno_manager = XenoManager.new()
	xeno_manager.name = "XenoManager"
	add_child(xeno_manager)

	magnetic_manager = MagneticManager.new()
	magnetic_manager.name = "MagneticManager"
	add_child(magnetic_manager)

	power_manager = PowerManager.new()
	power_manager.name = "PowerManager"
	power_manager.set_resource_manager(resource_manager)
	add_child(power_manager)

	combat_manager = CombatManager.new()
	combat_manager.docking_enabled = true   # l'Aggancio si gioca tra Sortita e Boss
	combat_manager.name = "CombatManager"
	combat_manager.set_harmony_manager(harmony_manager)
	add_child(combat_manager)

	damage_manager = DamageManager.new()
	damage_manager.name = "DamageManager"
	add_child(damage_manager)
	damage_manager.passage_collapsed.connect(func(cell):
		_log_event("💥 Crollato un tratto di rete al piano %d: non ci si passa finché un Manutentore non lo riapre" % -cell.y))
	damage_manager.passage_reopened.connect(func(cell):
		_log_event("🔧 Riaperto il tratto di rete al piano %d" % -cell.y))
	damage_manager.room_destroyed.connect(func(room: RoomData):
		_log_alert("💥 DISTRUTTA: %s Lv%d (%s)" % [SectionView._room_name(room.type), room.level, room.last_cause]))
	damage_manager.prisoners_lost.connect(func(count: int):
		_log_event("👾 Nella confusione %s" % ("il prigioniero è scappato" if count == 1 else "i prigionieri sono scappati")))
	damage_manager.shaft_collapsed.connect(func(room: RoomData):
		if LaunchBays.is_antenna(room):
			_log_alert("💥 CROLLATA l'antenna della Sala Trasmissioni: niente dirette finché un Manutentore non la rimette su")
		elif not _vanguard:            # l'avanguardia ha il suo messaggio
			_log_alert("💥 CROLLATO %s: di lì non si parte finché un Manutentore non lo sgombera" % _shaft_name(room)))
	damage_manager.shaft_reopened.connect(func(room: RoomData):
		_log_event("🔧 L'antenna della Sala Trasmissioni è di nuovo in piedi" if LaunchBays.is_antenna(room)
			else "🔧 Sgomberato %s: si può di nuovo partire" % _shaft_name(room)))
	damage_manager.wire_burned.connect(func(_wire):
		# Un colpo solo può bruciarne diverse: un messaggio per tutte
		_burned_wires += 1
		if _burned_wires == 1:
			_report_burned_wires.call_deferred())

	raid_manager = RaidManager.new()
	raid_manager.name = "RaidManager"
	raid_manager.hold = func(): return _combat_view != null or _closing_view != null
	add_child(raid_manager)

	patrol_manager = PatrolManager.new()
	patrol_manager.name = "PatrolManager"
	patrol_manager.hold = raid_manager.hold
	add_child(patrol_manager)
	# Chi cambia stanza ci va a piedi
	walk_manager = WalkManager.new()
	walk_manager.name = "WalkManager"
	walk_manager.hold = raid_manager.hold
	walk_manager.clock = func(): return section_view._anim_time
	add_child(walk_manager)
	section_view.walks = walk_manager

	save_manager = SaveManager.new()
	save_manager.name = "SaveManager"
	add_child(save_manager)

	tutorial_manager = TutorialManager.new()
	tutorial_manager.name = "TutorialManager"
	tutorial_manager.set_staff_manager(staff_manager)
	add_child(tutorial_manager)
	advisor = AdvisorManager.new()
	advisor.name = "AdvisorManager"
	advisor.resources = resource_manager
	advisor.staff_manager = staff_manager
	add_child(advisor)

	error_handler = ErrorHandler.new()
	error_handler.name = "ErrorHandler"
	add_child(error_handler)

	# Dipendenze tra manager: solo dopo che sono stati creati tutti
	nuclear_manager.setup(damage_manager, sanity_manager)
	psychic_manager.setup(damage_manager, staff_manager, harmony_manager)
	biome_manager.setup(damage_manager, wellbeing_manager, sanity_manager)
	wellbeing_manager.setup(harmony_manager)
	relations_manager.setup(harmony_manager)
	staff_events_manager.setup(harmony_manager, staff_manager)
	trauma_manager.setup(damage_manager)
	raid_manager.setup(damage_manager, sanity_manager)


func _connect_signals() -> void:
	# Segnali GameState → UI
	GameState.room_changed.connect(_refresh_ui)
	GameState.staff_changed.connect(_refresh_ui)
	GameState.armonia_changed.connect(func(_v): _refresh_ui())

	error_handler.error_message.connect(_refuse)

	# Ciclo di lavoro: scoperta Carattere e risoluzione diverbi (Req 10.4-10.7)
	resource_manager.cycle_completed.connect(_on_work_cycle)

	# Rete energetica: a ogni ciclo, prima della produzione (Accumulatori, Quantistica)
	resource_manager.cycle_started.connect(_on_power_cycle)

	# Stipendi e Sanità Mentale: a 0 il personale si ammutina
	resource_manager.payroll_processed.connect(_on_payroll)
	sanity_manager.mutiny.connect(_on_mutiny)
	for toggle: Button in [build_toggle, robot_toggle, power_toggle, staff_toggle]:
		toggle.set_meta("cassetto", true)
	for button: Button in [hud.map_button, hud.research_button, hud.log_button]:
		button.set_meta("suono", "apri")
	game_over_dialog.confirmed.connect(_on_game_over_confirmed)
	# Chiudere la finestra con la × non deve lasciare il gioco in pausa senza uscita
	game_over_dialog.canceled.connect(_on_game_over_confirmed)
	game_over_dialog.add_button("Nuova partita+", true, "ng_plus")
	game_over_dialog.custom_action.connect(func(action):
		if action == "ng_plus":
			GameState.ng_plus_techs = GameState.techs.duplicate()
			get_tree().paused = false
			_go_to(SETUP_SCENE))
	trauma_confirm.confirmed.connect(_on_trauma_launch_confirmed)
	trauma_confirm.canceled.connect(_on_launch_cancelled)

	# StaffManager → HarmonyManager (diverbi da incompatibilità)
	staff_manager.diverbio_generated.connect(
		func(a, b, cause): harmony_manager.generate_diverbio(a, b, cause)
	)

	# Pannelli → manager
	staff_panel.recruit_requested.connect(_on_recruit)
	staff_panel.assign_room_requested.connect(_on_assign_room)
	staff_panel.assign_robot_requested.connect(_on_assign_robot)
	staff_panel.assign_support_requested.connect(_on_assign_support)
	resource_manager.load_ready.connect(func(id):
		_log_event("🚀 %s pronto: l'Officina l'ha caricato sulla navicella di supporto." % SupportShip.load_name(id)
			if SupportShip.slots().any(func(s): return s["id"] == id and s["ready"]) else "🚀 %s pronto, in magazzino." % SupportShip.load_name(id)))
	resource_manager.part_ready.connect(func():
		if SpareParts.stock() >= SpareParts.capacity():
			_log_event("📦 Il Magazzino è pieno: %s." % SpareParts.describe()))
	resource_manager.weapon_ready.connect(func(id):
		Audio.play("squillo_potenzia")
		_log_event("⚔ L'Armeria ha finito %s: si monta dal pannello del Robot." % Armory.article(id)))
	staff_panel.unassign_requested.connect(func(s): staff_manager.unassign(s))
	section_view.assign_cancelled.connect(_cancel_assigning)
	GameState.staff_changed.connect(_update_assign_targets)
	robot_panel.upgrade_requested.connect(_on_upgrade_robot)
	robot_panel.launch_requested.connect(_on_launch)
	robot_panel.ally_requested.connect(_on_send_ally)
	robot_panel.support_pilot_chosen.connect(_on_assign_support)
	staff_panel.schedule_requested.connect(open_schedule)
	hud.schedule_requested.connect(open_schedule)
	robot_panel.resource_manager = resource_manager
	hud.menu_requested.connect(return_to_menu)
	hud.research_requested.connect(_open_research)
	hud.map_requested.connect(_open_map)
	hud.log_requested.connect(_open_log)
	hud.resources = resource_manager
	hud.manual_requested.connect(_open_manual)
	manual = ManualPanel.new()
	manual.resources = resource_manager
	add_child(manual)
	manual.closed.connect(_close_manual)
	schedule_panel = SchedulePanel.new()
	add_child(schedule_panel)
	schedule_panel.closed.connect(_close_schedule)
	spotlight = Spotlight.new()
	spotlight.target = _guide_target
	add_child(spotlight)
	advisor.advice_ready.connect(_on_advice)
	hud.pause_toggled.connect(set_time_paused)
	log_panel = LogPanel.new()
	add_child(log_panel)
	log_panel.closed.connect(func(): log_panel.visible = false)
	map_panel.closed.connect(func(): map_overlay.visible = false)
	map_panel.move_requested.connect(_on_move_base)
	research_panel.closed.connect(func(): research_overlay.visible = false)
	research_panel.research_started.connect(_on_research_started)
	research_panel.project_requested.connect(func():
		research_overlay.visible = false
		_open_project())
	%ProjectButton.pressed.connect(_open_project)
	project_box.resource_manager = resource_manager
	project_box.power_manager = power_manager
	project_box.charge_requested.connect(_on_charge)
	project_box.line_requested.connect(_on_feed_line)
	info_label.get_parent().add_child(project_box)
	info_label.get_parent().move_child(project_box, 0)
	forge_box.resource_manager = resource_manager
	forge_box.requested.connect(_on_forge)
	info_label.get_parent().add_child(forge_box)
	info_label.get_parent().move_child(forge_box, 0)
	parts_box.resource_manager = resource_manager
	info_label.get_parent().add_child(parts_box)
	info_label.get_parent().move_child(parts_box, 0)
	prison_box.deliver_requested.connect(_on_deliver_prisoner)
	prison_box.study_requested.connect(_on_study_prisoner)
	info_label.get_parent().add_child(prison_box)
	info_label.get_parent().move_child(prison_box, 0)
	resource_manager.project_moved.connect(_on_project_moved)

	# CombatManager → cambio fase e fine combattimento
	assault_panel = AssaultPanel.create(self)
	assault_panel.launched.connect(_start_final_assault)
	city_choice = CityChoicePanel.create(self)
	city_choice.chosen.connect(_choose_defense)
	fight_report = FightReport.create(self)
	fight_report.closed.connect(_on_fight_report_closed)
	add_child(SoundDirector.new(self))
	combat_manager.phase_changed.connect(_on_combat_phase_changed)
	combat_manager.combat_ended.connect(_on_combat_ended)

	_connect_raids()

	# TutorialManager → indicazione corrente e completamento
	tutorial_manager.step_changed.connect(func(_s): _update_tutorial_panel())
	GameState.room_changed.connect(_update_tutorial_panel)
	GameState.staff_changed.connect(_update_tutorial_panel)
	tutorial_manager.tutorial_completed.connect(_on_tutorial_completed)


# --- Costruzione e stanze ---

## Pulsanti di costruzione nel pannello → chiave di BUILD_TYPES
const _BUILD_BUTTONS := {
	"BuildSite": "site", "BuildLab": "lab", "BuildGenerator": "generator", "BuildHangar": "hangar", "BuildShipHangar": "ship_hangar",
	"BuildSupportHangar": "support_hangar",
	"BuildQuarters": "quarters", "BuildWorkshop": "workshop", "BuildFoundry": "foundry", "BuildRadar": "radar", "BuildGuardhouse": "guardhouse",
	"BuildTraining": "training", "BuildBar": "bar", "BuildArmory": "armory", "BuildStore": "store", "BuildCanteen": "canteen", "BuildCell": "cell", "BuildStudio": "studio",
	"BuildInfirmary": "infirmary", "BuildLibrary": "library", "BuildGameRoom": "game_room",
	"BuildZenGarden": "zen_garden", "BuildBattery": "battery", "BuildWaste": "waste",
	"BuildGreenhouse": "greenhouse", "BuildStabilizer": "stabilizer"
}
## Che cosa si disegna sulla mappa → pulsante nel pannello Costruisci
const _LINK_BUTTONS := {
	BaseGraph.CORRIDOIO: "corridor_button",
	BaseGraph.SCALA: "stairs_button",
	BaseGraph.ASCENSORE: "elevator_button",
	SectionView.REMOVE: "remove_link_button",
	Defenses.DOOR: "door_button",
	Defenses.TURRET: "turret_button"
}
const _LINK_HINTS := {
	BaseGraph.CORRIDOIO: "Corridoio: premi e trascina in orizzontale · clic destro o Esc per finire",
	BaseGraph.SCALA: "Scala: premi e trascina in verticale, su una colonna libera · clic destro o Esc per finire",
	BaseGraph.ASCENSORE: "Ascensore: premi e trascina in verticale, su una colonna libera · clic destro o Esc per finire",
	SectionView.REMOVE: "Togli: premi e trascina sui tratti da togliere · clic destro o Esc per finire",
	Defenses.DOOR: "Porta blindata: clicca una casella di corridoio · clic destro o Esc per finire",
	Defenses.TURRET: "Torretta: clicca una casella di corridoio illuminato · clic destro o Esc per finire",
}
## Mentre si disegna gli attrezzi prendono il posto dei pulsanti sopra la mappa, così non la coprono
var link_bar: HBoxContainer
var _link_tools := {}            # attrezzo → pulsante della barretta


func _make_link_bar() -> void:
	link_bar = HBoxContainer.new()
	link_bar.visible = false
	link_bar.add_theme_constant_override("separation", %Toolbar.get_theme_constant("separation"))
	for kind in _LINK_BUTTONS:
		var button := Button.new()
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.text = String(get(_LINK_BUTTONS[kind]).text).get_slice("\n", 0)
		button.tooltip_text = get(_LINK_BUTTONS[kind]).tooltip_text
		button.pressed.connect(_start_drawing.bind(kind))
		link_bar.add_child(button)
		_link_tools[kind] = button
	var done := Button.new()
	done.text = "Fatto"
	done.focus_mode = Control.FOCUS_NONE
	done.theme_type_variation = RobosawaTheme.PRIMARY_BUTTON
	done.pressed.connect(_stop_building)
	link_bar.add_child(done)
	%Toolbar.add_child(link_bar)
	%Toolbar.move_child(link_bar, 0)


func _show_link_bar(on: bool) -> void:
	link_bar.visible = on
	_update_toolbar()


## Gli attrezzi della rete o dell'impianto prendono il posto dei pulsanti dei pannelli.
func _update_toolbar() -> void:
	var tools := link_bar.visible or power_board.bar.visible
	for toggle: Button in [build_toggle, robot_toggle, power_toggle, staff_toggle, %PlantButton]:
		toggle.visible = not tools
	%ProjectButton.visible = not tools and StoryManager.act() == 3


# --- Impianto elettrico ---

var power_board := PowerBoard.new()


func _make_power_board() -> void:
	add_child(power_board)
	power_board.setup(self, section_view)
	power_board.bar.add_theme_constant_override("separation", %Toolbar.get_theme_constant("separation"))
	%Toolbar.add_child(power_board.bar)
	%Toolbar.move_child(power_board.bar, 0)
	%MapStage.add_child(power_board.box_panel)
	for button: Button in [%PlantButton, %OpenPlantButton, %ShowPlantButton]:
		button.pressed.connect(show_power_view.bind(true))
	connect_button.pressed.connect(_on_connect_room)


## Passa alla vista dell'impianto elettrico, o torna a quella normale.
func show_power_view(on: bool) -> void:
	_stop_assigning()
	_stop_building()
	show_right_panel("")
	section_view.power_report = _last_grid_report
	section_view.show_electric(on)
	power_board.bar.visible = on
	_update_toolbar()
	if on:
		power_board.use("")
	else:
		power_board.close_box()
		_show_error("")


## «Collega»: la linea più economica dalla stanza a un Generatore che abbia ancora kW.
func _on_connect_room() -> void:
	var open_box: Vector2i = _last_grid_report.get("open_box", {}).get(_selected_room_id, BaseLayout.NO_CELL)
	if open_box != BaseLayout.NO_CELL:
		show_power_view(true)
		power_board.show_box(open_box)
		return
	var plan := power_manager.plan_connection(_selected_room_id)
	if plan["error"] != "":
		_refuse(plan["error"])
	elif power_board.lay(plan["kind"], plan["path"]) and plan["weak"]:
		_show_error("Collegata, ma i Generatori non hanno abbastanza kW per tutti: ne serve un altro" if _last_grid_report["capacity"] > 0.0 \
			else "Collegata. Si accenderà quando un Manutentore farà partire il Generatore")


## Il pulsante «Collega» c'è solo quando serve: stanza staccata, o al buio perché la linea è piena.
func _update_connect_button(room: RoomData) -> void:
	var why: String = _last_grid_report.get("why", {}).get(room.id, "")
	var alone := room.type in [RoomData.RoomType.GENERATORE, RoomData.RoomType.ACCUMULATORE] and _is_alone(room.id)
	connect_button.visible = Wiring.required and room.is_active and (why in ["staccata", "linea", "fusibile", "interruttore"] or alone or room.on_battery)
	if not connect_button.visible:
		return
	if why in ["fusibile", "interruttore"]:
		connect_button.disabled = false
		connect_button.text = "🔌 Apri la scatola"
		connect_button.tooltip_text = "Il suo ramo è staccato: %s dalla scatola di derivazione" % (
			"ripristina il fusibile" if why == "fusibile" else "riaccendilo")
		return
	var plan := power_manager.plan_connection(room.id)
	connect_button.disabled = plan["error"] != ""
	connect_button.text = "🔌 Collega" if plan["error"] != "" else "🔌 %s (%d⚙️)" % [
		"Seconda linea" if why == "linea" else "Collega", plan["cost"]]
	connect_button.tooltip_text = plan["error"] if plan["error"] != "" else "Tira la %s più corta fino a %s. Per scegliere tu dove passa apri l'impianto (E)" % [
		String(Wiring.NAMES[plan["kind"]]).to_lower(), "una linea o un Generatore che abbia kW liberi" if not plan["weak"] else "un Generatore"]


## Un Generatore (o un Accumulatore) che non è unito a nessun altro Generatore.
func _is_alone(id: int) -> bool:
	var net: PowerNet = GameState.base_graph.power_net()
	var others := net.generators()
	others.erase(net.room_node[id])
	return not others.is_empty() and not net.reach(others).has(net.room_node[id])


## Da adesso trascinare sulla mappa disegna: si va avanti finché non si preme «Fatto».
func _start_drawing(kind: String) -> void:
	_stop_assigning()
	close_room_box()
	show_right_panel("")
	section_view.start_drawing(kind)
	_show_link_bar(true)
	for tool: String in _link_tools:
		_link_tools[tool].set_pressed_no_signal(tool == kind)
	_link_tools[BaseGraph.ASCENSORE].disabled = not ResearchManager.has(BaseLayout.ELEVATOR_TECH)
	_show_error(_LINK_HINTS[kind])


## Smette di costruire (stanze, rete o canaline).
func _stop_building() -> void:
	if section_view.electric:
		for tool: String in power_board.tools:
			power_board.tools[tool].set_pressed_no_signal(false)
	section_view.stop_placing()
	_show_link_bar(false)


func _on_line_drawn(kind: String, from: Vector2i, to: Vector2i) -> void:
	if kind == SectionView.REMOVE:
		if RaidManager.inside():
			_refuse(RaidManager.NO_WORKS)
			return
		var refund := base_manager.remove_line(from, to)
		if refund < 0:
			_refuse("Qui non c'è niente da togliere")
			return
		Audio.play("demolisci")
		_show_error("Tolto: +%d⚙️" % refund)
		return
	if kind in Defenses.NAMES:
		_build_defense(kind, to)
		return
	var plan := BaseLayout.plan_line(kind, from, to)
	if plan["error"] != "":
		_refuse(plan["error"])
		return
	if not error_handler.check_build_resources(plan["cost"]):
		return
	if base_manager.build_line(kind, from, to) == "":
		Audio.play("scava")
		_show_error("%s: −%d⚙️" % [BaseLayout.PASSAGE_NAMES[kind], plan["cost"]])


func _build_defense(kind: String, cell: Vector2i) -> void:
	var error := base_manager.build_defense(kind, cell)
	if error != "":
		_refuse(error)
		return
	Audio.play("costruisci")
	_show_error("%s: −%s%s" % [Defenses.NAMES[kind], Defenses.cost_text(kind),
		". Qui è buio: per sparare le serve un corridoio illuminato" if kind == Defenses.TURRET and not GameState.base_graph.lit_cells().has(cell) else ""])


## Pulsante di costruzione: entra in modalità costruzione, poi si sceglie il posto nella sezione.
func _build_room(type: String) -> void:
	var room_type: RoomData.RoomType = BUILD_TYPES[type]
	if room_type not in LaunchBays.UNCOUNTED and not error_handler.check_room_limit(LaunchBays.counted_rooms()):
		return
	if not error_handler.check_room_resources(room_type):
		return
	tube_button.set_pressed_no_signal(false)
	_stop_assigning()
	_stop_building()
	section_view.start_placing(room_type)
	show_right_panel("")
	_show_error("Scegli dove costruire %s: clic sinistro per costruire, destro per annullare" % SectionView._room_name(room_type))


## Costruisce la stanza nella casella scelta (angolo in alto a sinistra).
func _place_room(room_type: RoomData.RoomType, cell: Vector2i) -> void:
	if room_type not in LaunchBays.UNCOUNTED and not error_handler.check_room_limit(LaunchBays.counted_rooms()):
		return
	var error := BaseLayout.placement_error(room_type, cell)
	if error != "":
		_refuse(error)
		return
	if not error_handler.check_room_resources(room_type, BaseLayout.placement_cost(room_type, cell) - RoomData.BASE_COSTS[room_type]):
		return
	var room_id := base_manager.place_room(room_type, cell)
	if room_id < 0:
		return
	_stop_building()
	Audio.play("costruisci")
	_selected_room_id = room_id
	_box_on_right = _hides_the_machine(GameState.base_graph.nodes[room_id])
	_refresh_ui()
	var graph: BaseGraph = GameState.base_graph
	var isolated := graph.nodes.size() > 1 and graph.get_neighbors(room_id, "corridoio").is_empty()
	if isolated:
		_show_error("Stanza isolata: portale accanto un corridoio o una scala, da «🏗 Costruisci»")
	if connect_button.visible and not connect_button.disabled:
		_show_error("%s la corrente: premi «🔌 Collega» nel riquadro, oppure tira tu una canalina dall'impianto (E)" % (
			"Stanza isolata: le serve un corridoio o una scala. E manca" if isolated else "Manca"))


func _on_upgrade_room() -> void:
	var graph: BaseGraph = GameState.base_graph
	if not graph.nodes.has(_selected_room_id):
		_refuse("Seleziona una stanza da potenziare")
		return
	var room: RoomData = graph.nodes[_selected_room_id]
	if not room.can_upgrade():
		_refuse("Livello massimo raggiunto")
		return
	if not error_handler.check_upgrade_resources(room.get_upgrade_metal_cost(), room.get_upgrade_research_cost(), room.get_upgrade_funds_cost()):
		return
	base_manager.upgrade_room(_selected_room_id)
	Audio.play("squillo_potenzia")


## Demolire chiede conferma e dice cosa si recupera e cosa si perde.
func _on_demolish() -> void:
	var error := base_manager.demolish_error(_selected_room_id)
	if error != "":
		_refuse(error)
		return
	var room: RoomData = GameState.base_graph.nodes[_selected_room_id]
	var lines: Array[String] = ["%s Lv%d: costa %d💰 e recuperi %d⚙️." % [
		SectionView._room_name(room.type), room.level, room.demolition_cost(), room.demolition_refund()],
		"Restano macerie: per %d minuti qui non si costruiscono altre stanze (un corridoio sì)." %
			roundi(RoomData.RUBBLE_CYCLES * ResourceManager.BASE_PRODUCTION_INTERVAL / 60.0)]
	var workers: int = GameState.staff.filter(func(s): return s.post_room_id == room.id or s.assigned_room_id == room.id).size()
	if workers > 0:
		lines.append("%s senza posto." % ("1 persona resta" if workers == 1 else "%d persone restano" % workers))
	if GameState.research.has(room.id):
		lines.append("L'analisi in corso si interrompe (il rottame torna in magazzino).")
	if room.type == RoomData.RoomType.ALLOGGI:
		var beds: int = staff_manager.get_max_capacity() - StaffManager.BEDS_PER_LEVEL * room.level
		if beds < GameState.staff.size():
			lines.append("Restano %d letti per %d persone." % [beds, GameState.staff.size()])
	if room.type == RoomData.RoomType.HANGAR and LaunchBays.needs_robot_hangar():
		lines.append("Senza un Hangar il Robot non può partire.")
	elif LaunchBays.is_hangar(room) and LaunchBays.pilot_of(room.id) != null:
		lines.append("La navicella di %s resta senza hangar: non potrà partire." % LaunchBays.pilot_of(room.id).name)
	demolish_confirm.set_meta("room_id", room.id)
	demolish_confirm.dialog_text = "\n".join(lines)
	demolish_confirm.popup_centered()


func _on_demolish_confirmed() -> void:
	var room_id: int = demolish_confirm.get_meta("room_id", -1)
	# Nel frattempo la stanza può essere stata distrutta, o può essere suonato l'allarme
	var error := base_manager.demolish_error(room_id)
	if error != "":
		_refuse(error)
		return
	var room_name := SectionView._room_name(GameState.base_graph.nodes[room_id].type)
	var price: int = GameState.base_graph.nodes[room_id].demolition_cost()
	var refund := base_manager.demolish_room(room_id)
	Audio.play("demolisci")
	_log_event("🧨 Demolizione: %s, −%d💰 +%d⚙️" % [room_name, price, refund])


func _on_room_selected(room_id: int) -> void:
	if _assigning != null:
		_assign_picked_room(room_id)
		return
	if tube_button.button_pressed and room_id != _selected_room_id:
		tube_button.set_pressed_no_signal(false)
		_connect_tube(_selected_room_id, room_id)
	_selected_room_id = room_id
	_box_on_right = _hides_the_machine(GameState.base_graph.nodes.get(room_id))
	power_board.close_box()
	Audio.play("seleziona")
	_refresh_ui()


## Tubo pneumatico tra la stanza selezionata e quella cliccata.
func _connect_tube(a: int, b: int) -> void:
	var plan := BaseLayout.plan_tube(a, b)
	if plan["error"] != "":
		_refuse(plan["error"])
		return
	if not error_handler.check_build_resources(plan["cost"]):
		return
	if base_manager.build_tube(a, b) == "":
		Audio.play("scava")
		_show_error("Tubo pneumatico costruito (%d⚙️)" % plan["cost"])


## Ricostruisce porte e cavi distrutti della stanza selezionata.
func _on_restore_links() -> void:
	if not GameState.base_graph.nodes.has(_selected_room_id):
		return
	var missing := base_manager.missing_links(_selected_room_id)
	var restored := base_manager.restore_links(_selected_room_id)
	if restored > 0:
		Audio.play("ripara")
	if restored < missing["corridors"] + missing["cables"]:
		_refuse("Risorse insufficienti: ripristinati %d collegamenti su %d" % [restored, missing["corridors"] + missing["cables"]])


# --- Personale ---

func _on_recruit(role: String) -> void:
	if not error_handler.check_staff_capacity(staff_manager.get_current_count(), staff_manager.get_max_capacity()):
		return
	var cost: int = StaffData.RECRUIT_COSTS[StaffData.Role[role]]
	if not error_handler.check_build_resources(cost, "fondi"):
		return
	var staff := staff_manager.recruit(role)
	if staff != null:
		Audio.play("squillo_recluta")
		Audio.say(staff, "pronto", 0.9)
		_show_error("Reclutato: %s" % staff.name)


## «→ stanza» nell'elenco del personale: con una stanza selezionata la persona ci va
## subito; altrimenti la stanza si sceglie sulla mappa (lo stesso pulsante annulla).
func _on_assign_room(staff: StaffData) -> void:
	if _assigning == staff:
		_cancel_assigning()
	elif GameState.base_graph.nodes.has(_selected_room_id):
		_assign_to(staff, _selected_room_id)
	else:
		_start_assigning(staff)


func _assign_to(staff: StaffData, room_id: int) -> bool:
	var error := staff_manager.assign_error(staff, room_id)
	if error != "" or not staff_manager.assign_to_room(staff, room_id):
		_refuse(error if error != "" else "Questo ruolo non può lavorare in questa stanza")
		return false
	Audio.play("assegna")
	Audio.say(staff, "pronto", 0.35)
	return true


## Si sceglie sulla mappa la stanza per staff: quelle dove può andare si illuminano.
func _start_assigning(staff: StaffData) -> void:
	_stop_building()
	_assigning = staff
	_update_assign_targets()
	staff_panel.set_assigning(staff)
	_show_error("Clicca la stanza per %s · clic destro o Esc per annullare" % staff.name)


## Ricalcola dove può andare la persona (i posti cambiano mentre si sceglie).
func _update_assign_targets() -> void:
	if _assigning == null:
		return
	if _assigning not in GameState.staff:
		_stop_assigning()
		return
	var errors := {}
	for id in GameState.base_graph.nodes:
		errors[id] = staff_manager.assign_error(_assigning, id)
	section_view.start_assigning(_assigning, errors)


func _stop_assigning() -> void:
	if _assigning == null:
		return
	_assigning = null
	section_view.stop_assigning()
	staff_panel.set_assigning(null)


func _cancel_assigning() -> void:
	if _assigning != null:
		_stop_assigning()
		_show_error("Assegnazione annullata")


## Clic su una stanza mentre si sceglie: se la persona non può andarci si dice perché
## e si continua a scegliere.
func _assign_picked_room(room_id: int) -> void:
	var staff := _assigning
	var room_name := SectionView._room_name(GameState.base_graph.nodes[room_id].type)
	if staff.assigned_room_id == room_id:
		_stop_assigning()
		_show_error("%s è già in %s" % [staff.name, room_name])
	elif _assign_to(staff, room_id):
		_stop_assigning()
		_show_error("%s → %s%s" % [staff.name, room_name, _shift_note(staff)])


## Che turno gli è toccato, per chi va a lavorare.
func _shift_note(staff: StaffData) -> String:
	var post: RoomData = GameState.base_graph.nodes.get(staff.post_room_id)
	if post == null or staff.on_break != ShiftManager.Break.NONE or not StaffRules.is_worker(staff, post):
		return ""
	return " · 🌙 turno di notte, dalle 18" if staff.night_shift else " · ☀ turno di giorno, dalle 6"


func _on_assign_robot(staff: StaffData) -> void:
	if _assigning == staff:
		_stop_assigning()
	if not staff_manager.assign_to_robot(staff):
		_refuse("Il Robot ha già tutti i piloti richiesti")
	else:
		Audio.play("assegna")
		Audio.say(staff, "pronto", 0.35)


func _on_assign_support(staff: StaffData) -> void:
	if _assigning == staff:
		_stop_assigning()
	if staff_manager.assign_to_support(staff):
		Audio.play("assegna")
		Audio.say(staff, "pronto", 0.35)
	else:
		_refuse("Alla navicella di supporto serve il suo hangar")


## Ogni ciclo di produzione è un ciclo di lavoro per il personale assegnato.
func _on_work_cycle() -> void:
	advisor.grid = _last_grid_report
	advisor.on_cycle()
	if manual.visible:
		manual.refresh()
	_check_robot_repaired()
	for staff in GameState.staff:
		if staff.assigned_room_id == -1 and not staff.assigned_to_robot:
			continue
		var knew_primary := staff.primary_trait_discovered
		var knew_secondary := staff.secondary_trait_discovered
		staff.work_cycles += 1
		staff_manager.check_character_discovery(staff)
		if staff.primary_trait_discovered and not knew_primary:
			_log_event("Scoperto il carattere di %s: %s" % [staff.name, StaffData.Trait.keys()[staff.primary_trait].capitalize()])
		elif staff.secondary_trait_discovered and not knew_secondary:
			_log_event("Scoperto il carattere di %s: %s" % [staff.name, StaffData.Trait.keys()[staff.secondary_trait].capitalize()])
	harmony_manager.tick_diverbi()
	error_handler.check_harmony_critical()
	_tell_waiting()
	GameState.staff_changed.emit()
	# Il tempo che passa: un salvataggio ogni AUTOSAVE_EVERY_CYCLES cicli
	_cycles_since_autosave += 1
	if _cycles_since_autosave >= AUTOSAVE_EVERY_CYCLES:
		_autosave_dirty = true


# --- Robot e combattimento ---

func _on_upgrade_robot(stat_name: String) -> void:
	if not base_manager.upgrade_robot_stat(stat_name):
		_refuse("Potenziamento non possibile: risorse insufficienti o limite degli hangar raggiunto (si alza potenziandoli)")
	else:
		Audio.play("squillo_potenzia")


func _on_launch() -> void:
	if _combat_view != null or GameState.robot == null or _launching:
		return
	# Chi serve al lancio accorre, anche se dormiva
	shift_manager.recall_hangar_crew()
	# Mappa del mondo (GDD §6.3): il Robot parte solo per difendere una città attaccata
	if WorldManager.is_active():
		if WorldManager.is_travelling():
			_refuse("La Fortezza è in viaggio: il Robot non può partire")
			return
		if not WorldManager.is_alarm():
			if not StoryManager.can_launch_final():
				_refuse("Nessun attacco in corso: il Robot parte quando suona l'allarme")
			elif _can_take_off():      # se no l'assalto comincerebbe senza poter partire
				assault_panel.open()
			return
	if not _can_take_off():
		return
	# Dilemma del tram: due città attaccate, se ne può difendere una sola
	if WorldManager.is_active() and WorldManager.defending() == "":
		var targets := WorldManager.our_targets()
		if targets.size() == 1:
			WorldManager.set_defending(targets[0])
		else:
			city_choice.open(targets)
			return
	# Trama: duello con il Black Robot, Generale, assalto finale, Black Robot già sul posto
	if WorldManager.is_alarm():
		if GameState.attack.get("duel", false):
			GameState.story["fight"] = StoryManager.Fight.DUEL
		elif GameState.attack.get("general", false):
			GameState.story["fight"] = StoryManager.Fight.GENERAL
		elif GameState.attack.get("final", false):
			# Anche quando è lui a venire si guarda con che cosa si parte
			if not GameState.attack.get("seen", false):
				assault_panel.open()
				return
			GameState.story["fight"] = StoryManager.Fight.FINAL
			if not _check_betrayal():
				return
		elif GameState.attack.get("rival", false) and not GameState.attack.get("rival_choice", false):
			_ask_rival_choice()
			return
	# Chi resta a terra (pozzo crollato, hangar al buio) e, PTSD, chi è traumatizzato: si può partire
	# lo stesso, ma solo dopo una conferma
	var warnings: Array[String] = []
	var grounded := _grounded_pilots()
	if not grounded.is_empty():
		warnings.append("%s: il Robot si forma con %d navicelle su %d, e colpisce meno." % [
			"; ".join(grounded.map(func(p): return "%s resta a terra, %s" % [p["name"], p["grounded"]])),
			GameState.robot.get_required_pilots() - grounded.size(), GameState.robot.get_required_pilots()])
	var traumatized := _traumatized_pilots()
	if not traumatized.is_empty():
		warnings.append("%s %s traumatizzat%s: in combattimento rischia%s il Berserk o la Catatonia.\nMandarl%s al fronte costa %d di Lealtà." % [
			", ".join(traumatized.map(func(s): return s.name)),
			"è" if traumatized.size() == 1 else "sono", "o" if traumatized.size() == 1 else "i",
			"" if traumatized.size() == 1 else "no", "o" if traumatized.size() == 1 else "i",
			TraumaManager.LAUNCH_LOYALTY])
	if not warnings.is_empty():
		warnings.append("Lanciare comunque?")
		trauma_confirm.title = "Piloti traumatizzati" if grounded.is_empty() else "Non partono tutti"
		trauma_confirm.dialog_text = "\n".join(warnings)
		trauma_confirm.popup_centered()
		return
	_launch_with_scramble()


## Il Robot può partire? Se no lo dice (ErrorHandler): Piloti, Tecnici, hangar.
func _can_take_off() -> bool:
	if not error_handler.check_combat_pilots(GameState.robot.assigned_pilots.size(), GameState.robot.get_required_pilots()):
		return false
	# I pezzi del Modulare li può portare la navicella di supporto: allora la catapulta non serve
	if SupportShip.launcher() != SupportShip.SHIP and not error_handler.check_launch_crew(CombatManager.count_launch_technicians(),
			GameState.robot.get_required_support()):
		return false
	if LaunchBays.needs_robot_hangar() and not (error_handler.check_launch_path(GameState.base_graph) and error_handler.check_hangar_power(GameState.base_graph)):
		return false
	if LaunchBays.required and not error_handler.check_ship_hangars(ScrambleTime.compute()["pilots"]):
		return false
	return error_handler.check_pilot_health(wellbeing_manager.unfit_pilots())


func _choose_defense(region_id: String) -> void:
	if not WorldManager.is_alarm():
		return
	WorldManager.set_defending(region_id)
	if StoryManager.ally_can_go():
		for other: String in GameState.attack["targets"]:
			if other != region_id:
				_log_event(StoryManager.send_ally(other))
	_on_launch()


## Atto III: una città affidata al Robot nero, mentre il nostro resta a casa (o va nell'altra).
func _on_send_ally() -> void:
	if not StoryManager.ally_can_go() or _combat_view != null or _launching:
		return
	var targets: Array = GameState.attack["targets"]
	var choices := targets.map(func(t): return { "label": "%s (Panico %d)" % [WorldManager.region_name(t), GameState.regions[t]["panic"]],
		"action": func():
			if StoryManager.ally_can_go() and t in GameState.attack["targets"]:
				_log_event(StoryManager.send_ally(t))
				_refresh_ui() })
	choices.append({ "label": "Annulla", "action": func(): pass })
	show_story(StoryManager.tell("Mandare {robot_nero}?"), StoryManager.tell("Ce la fa %d volte su 10, e ogni città che gli affidi il rischio cala di %d punti: adesso è del {rischio}%%.\n\n%s") % [
		roundi(StoryData.ALLY_SAVES * 10), StoryData.RISK_PER_CITY,
		"Il tuo Robot resta a casa: niente ricompensa, e l'attacco è chiuso." if targets.size() == 1 else "L'altra città aspetta il tuo Robot: se non parti, resta senza difesa."], choices)


func _traumatized_pilots() -> Array:
	var grounded := _grounded_pilots().map(func(p): return p["id"])
	return GameState.staff.filter(func(s): return s.id in GameState.robot.assigned_pilots and s.is_traumatized() and s.id not in grounded)


## I Piloti che non possono partire dal loro hangar (ScrambleTime.compute).
func _grounded_pilots() -> Array:
	return ScrambleTime.compute()["pilots"].filter(func(p): return p["grounded"] != "")


## Lancio confermato con piloti traumatizzati: non dimenticano di esserci stati mandati.
func _on_trauma_launch_confirmed() -> void:
	if WorldManager.is_active() and not WorldManager.is_alarm():
		return      # l'allarme è finito mentre si leggeva
	for s in _traumatized_pilots():
		LoyaltyManager.modify(s, -TraumaManager.LAUNCH_LOYALTY)
	_launch_with_scramble()


# Zona Gialla: mentre i Piloti corrono in cabina il nemico colpisce la base
const SCRAMBLE_YELLOW_DAMAGE := 10
const SCRAMBLE_YELLOW_DAMAGE_PER_LEVEL := 2


func _lead_pilot() -> StaffData:
	for s: StaffData in GameState.staff:
		if s.id in GameState.robot.assigned_pilots:
			return s
	return null


## Allarme: calcola lo Scramble Time e lancia il Robot con le sue conseguenze.
func _launch_with_scramble() -> void:
	var scramble := ScrambleTime.compute()
	var zone: ScrambleTime.Zone = scramble["zone"]
	var message := "Scramble %s: " % ScrambleTime.describe(scramble["seconds"])
	var late: Array = scramble["pilots"].filter(func(p): return p["late"] > 0.0)
	# Rifornimento: senza Energia il Robot parte a secco, freddo come in Zona Rossa
	var refuel := CombatManager.refuel_cost()
	if not CombatManager.pay_refuel():
		message = "Rifornimento insufficiente (%d⚡): Robot a secco! " % refuel + message
		zone = ScrambleTime.Zone.ROSSA
	elif zone == ScrambleTime.Zone.ROSSA and FinalAssault.is_ours():
		zone = ScrambleTime.Zone.GIALLA      # nessuno ci corre dietro: il Robot fa in tempo a scaldarsi
	match zone:
		ScrambleTime.Zone.VERDE:
			message += "iniziativa! Al primo turno i nemici non rispondono."
		ScrambleTime.Zone.GIALLA when FinalAssault.is_ours():
			message += "si parte quando siamo pronti noi."
		ScrambleTime.Zone.GIALLA when not WorldManager.is_home_attack():
			# Attacco lontano dalla base: nell'attesa è la città a subire danni
			WorldManager.modify_panic(WorldManager.defending(), WorldManager.LATE_PANIC, "arrivo in ritardo")
			message += "il Robot parte, ma intanto %s subisce danni (Panico +%d)." % [
				WorldManager.region_name(WorldManager.defending()), WorldManager.LATE_PANIC]
		ScrambleTime.Zone.GIALLA:
			var damage := int((SCRAMBLE_YELLOW_DAMAGE + SCRAMBLE_YELLOW_DAMAGE_PER_LEVEL * EnemyManager.current_level())
				* GameData.base_damage_multiplier(GameState.base_type))
			message += "il Robot parte, ma il nemico colpisce %s." % _enemy_strike(damage)
		ScrambleTime.Zone.ROSSA:
			message += "Robot freddo: scudi al 50%%, armi scariche nei primi %d turni." % CombatManager.COLD_TURNS
	if not late.is_empty():
		message += " Pozzo di lancio rovinato: %s." % ", ".join(late.map(func(p): return "%s arriva %d s dopo" % [p["name"], int(p["late"])]))
	var support: Dictionary = scramble["support"]
	if SupportShip.flies() and support["grounded"] == "" and support["late"] >= 1.0:
		message += " La navicella di supporto arriva %d s dopo." % ceili(support["late"])
	elif SupportShip.is_ready() and support["grounded"] != "":
		message += " La navicella di supporto resta a terra: %s." % support["grounded"]
	combat_manager.scramble_message = message
	_log_event(message)
	# Ultimo salvataggio prima dello scontro (durante il combattimento non si salva)
	save_game()
	combat_manager.plan = FightPlan.decide(UiSettings.quick_fights)
	combat_manager.sortie_auto = false
	Audio.play("lancio")
	Audio.say(_lead_pilot(), "urlo", 0.7)
	if UiSettings.farewells_enabled() and is_visible_in_tree() and LaunchBays.required:
		await _play_launch(scramble["pilots"] + ([support] if SupportShip.flies() else []))
		if not is_inside_tree():
			return
	combat_manager.start_combat(zone, scramble["pilots"], support)


## Il nemico arriva alla base: colpisce una stanza a caso o, più in vista, il portello di un hangar.
## Ritorna che cosa ha colpito, per i messaggi.
func _enemy_strike(damage: int) -> String:
	var graph: BaseGraph = GameState.base_graph
	var bays := graph.nodes.values().filter(func(r): return LaunchBays.has_shaft(r.type) and not LaunchBays.is_broken(r)) if LaunchBays.required else []
	if not bays.is_empty() and randf() < SHAFT_STRIKE:
		var bay: RoomData = bays.pick_random()
		damage_manager.damage_shaft(bay, damage)
		return "%s (%d danni)" % [_shaft_name(bay), damage]
	var room_ids: Array = graph.nodes.keys()
	var hit_id: int = room_ids[randi() % room_ids.size()]
	var room_name := _room_name(hit_id)
	# Feriti prima del danno: se la stanza crolla, il personale viene liberato
	var hurt := wellbeing_manager.on_room_hit(hit_id)
	damage_manager.apply_damage_to_room(hit_id, damage, "attacco nemico")
	return "%s (%d danni%s)" % [room_name, damage, _injury_text(hurt)]


func _shaft_name(room: RoomData) -> String:
	if LaunchBays.is_antenna(room):
		return "l'antenna della Sala Trasmissioni"
	var pilot := LaunchBays.pilot_of(room.id)
	return "il pozzo di lancio %s" % ("dell'Hangar" if room.type == RoomData.RoomType.HANGAR else
		"della navicella di supporto" if room.type == RoomData.RoomType.HANGAR_SUPPORTO else
		"di %s" % pilot.name if pilot != null else "di un hangar")


# --- Il lancio visto dalla base ---

var _vanguard := false
const SHAFT_STRIKE := 0.35       # quante volte il nemico mira a un portello invece che a una stanza
var _launching := false
signal _launch_skipped


## Le navicelle escono dai pozzi, una dopo l'altra; un clic o un tasto e si passa allo scontro.
func _play_launch(pilots: Array) -> void:
	var bays := {}
	for p: Dictionary in pilots:
		if p["grounded"] == "":
			bays[p["hangar"]] = bays.size() * 0.22 + (0.8 if p["late"] > 0.0 else 0.0)
	if LaunchBays.needs_robot_hangar():
		bays[ScrambleTime.launch_hangar()] = 0.45
	_launching = true
	_stop_building()
	_stop_assigning()
	show_right_panel("")
	show_staff_panel(false)
	close_room_box()
	var was_paused := time_paused
	set_time_paused(true)
	hud.show_paused(was_paused)
	var shield := Control.new()
	shield.name = "LaunchShield"
	shield.set_anchors_preset(Control.PRESET_FULL_RECT)
	shield.mouse_filter = Control.MOUSE_FILTER_STOP
	shield.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed:
			_launch_skipped.emit())
	add_child(shield)
	get_tree().create_timer(section_view.play_launch(bays)).timeout.connect(func():
		if _launching:
			_launch_skipped.emit())
	await _launch_skipped
	_launching = false
	LaunchArt.stop()
	shield.queue_free()
	set_time_paused(was_paused)


func _on_combat_phase_changed(phase: CombatManager.CombatPhase) -> void:
	var leaving: Control = null      # la Sortita appena finita, che chiude la sua scena
	if _combat_view != null:
		if phase == CombatManager.CombatPhase.NONE and fight_report.is_open():
			# Fine dello scontro: l'ultima scena resta sotto il resoconto
			_closing_view = _combat_view
			_closing_view.process_mode = Node.PROCESS_MODE_ALWAYS
		elif _combat_view.has_method("play_farewell") and UiSettings.farewells_enabled():
			leaving = _combat_view
		else:
			_combat_view.queue_free()
		_combat_view = null

	match phase:
		CombatManager.CombatPhase.SHOOTER:
			_combat_view = ShooterScene.instantiate()
		CombatManager.CombatPhase.DOCKING:
			_combat_view = DockingScene.instantiate()
		CombatManager.CombatPhase.ROBOT:
			_combat_view = RobotScene.instantiate()
		_:
			if leaving != null:
				leaving.queue_free()
			return

	add_child(_combat_view)
	if leaving != null:
		_play_farewell(leaving, _combat_view)
	resource_manager.robot_away = true
	# Lo scontro è in tempo reale: la base riparte
	if time_paused:
		set_time_paused(false)
	_combat_view.set_combat_manager(combat_manager)


## La chiusura della Sortita resta sopra la fase dopo, che comincia quando è finita.
func _play_farewell(leaving: Control, next: Control) -> void:
	move_child(leaving, next.get_index())
	next.process_mode = Node.PROCESS_MODE_DISABLED
	leaving.farewell_done.connect(func():
		leaving.queue_free()
		if _combat_view != null:
			_combat_view.process_mode = Node.PROCESS_MODE_INHERIT)
	leaving.play_farewell()


## Il resoconto mette in pausa finché non lo si chiude; poi viene la trama, se c'è.
func _show_fight_report(victory: bool, lines: Array) -> void:
	if not UiSettings.fight_reports_enabled() or game_over_dialog.visible:
		return
	var region := "di là dal varco" if combat_manager.beyond else WorldManager.region_name(_fought_in) if _fought_in != "" else ""
	fight_report.show_report(victory, "%s Lv%d%s" % [EnemyManager.title(combat_manager.encounter),
		combat_manager.encounter.get("level", 1), " — " + region if region != "" else ""], lines,
		_ending_seconds())
	get_tree().paused = true


## Quanto dura l'ultima scena prima della scheda del resoconto.
func _ending_seconds() -> float:
	if _combat_view != null and _combat_view.get("duel_panel") != null:
		return BossStage.ENDING_SECONDS
	if _combat_view != null and _combat_view.has_method("play_farewell"):
		return SortieStage.ENDING_SECONDS
	return FightReport.DELAY


func _on_fight_report_closed() -> void:
	if _closing_view != null:
		_closing_view.queue_free()
		_closing_view = null
	get_tree().paused = false
	_refresh_ui()      # l'allarme è finito
	if not _pending_story.is_empty():
		var story := _pending_story
		_pending_story = []
		_play_story_scene(story[0], story[1])
	_tell_waiting()


func _on_combat_ended(victory: bool, rewards: Dictionary) -> void:
	resource_manager.robot_away = false
	var fitted := _fit_parts()
	_robot_was_damaged = GameState.robot.is_damaged()
	GameState.resources_changed.emit()
	sanity_manager.on_combat_ended(victory)
	wellbeing_manager.on_combat_ended(victory, combat_manager.all_ships())
	var crew: Array = combat_manager.all_ships().map(func(n): return n["pilot"])
	RelationsManager.on_combat_ended(victory, crew)
	LoyaltyManager.on_combat_ended(victory, crew)
	var veterans: Array = crew.map(func(p): return p.gain_experience(victory)).filter(func(t): return t != "")
	var aftermath := trauma_manager.on_combat_ended(victory, combat_manager.all_ships())
	GameState.support["launcher"] = ""       # la scelta del Modulare vale per un attacco
	GameState.staff_changed.emit()
	# Mappa del mondo: Panico e bonus della regione difesa, missione ONU
	var home_attack := WorldManager.is_home_attack()
	_fought_in = "" if FinalAssault.is_ours() else WorldManager.defending()
	var world_text := WorldManager.resolve_attack(victory)
	var mission_text := WorldManager.on_combat_for_mission(victory, combat_manager.command_log)
	# La diretta: dopo i conti del mondo
	var show := LiveShow.finish(combat_manager.live, victory, combat_manager.encounter.get("level", 1))
	var story_scene := StoryManager.on_combat_ended(victory)
	var deaths := _bury_dead()
	if deaths != "":
		mission_text += " " + deaths
	if sanity_manager.is_mutiny():
		return
	if UiSettings.fight_reports_enabled():
		_pending_story = [story_scene, victory]
	else:
		_play_story_scene.call_deferred(story_scene, victory)
	var notes: Array[String] = [fitted, _robot_damage_text()]
	var injured := wellbeing_manager.injured_pilots()
	if not injured.is_empty():
		notes.append("Piloti feriti: %s." % ", ".join(injured.map(func(s): return s.name)))
	if not veterans.is_empty():
		notes.append("; ".join(veterans) + ".")
	notes.append(_support_text())
	var fleet: Dictionary = combat_manager.region_ships
	if not fleet.is_empty():
		notes.append("🌍 Navi delle regioni: %d partite, %s." % [fleet["sent"], "nessuna è tornata" if fleet["back"] == 0
			else "tornate tutte" if fleet["back"] == fleet["sent"] else "una sola è tornata" if fleet["back"] == 1 else "%d tornate" % fleet["back"]])
	# Conseguenze dei crolli (Berserk che continua a combattere, Catatonia)
	notes.append(" ".join(aftermath))
	# Nemesi: i Viaggiatori hanno colpito la base, lo Sciame ha deposto le uova
	notes.append(_nemesis_aftermath())
	notes.append(world_text)
	notes.append_array(show["lines"])
	notes.append(mission_text)
	notes.assign(notes.map(func(t): return t.strip_edges()).filter(func(t): return t != ""))
	var injured_text := "" if notes.is_empty() else " " + " ".join(notes)
	if victory:
		# Reverse engineering: il Boss lascia rottami del tipo della sua famiglia
		var scraps := EnemyManager.scraps_for(combat_manager.encounter)
		_log_event(("💥 COLPO FINALE! " if combat_manager.last_command == "colpo_finale" else "") + "Vittoria! +%d Leghe, +%d Dati, +%d Fondi, %s.%s" % [
			rewards.get("leghe", 0), rewards.get("dati", 0), rewards.get("fondi", 0),
			", ".join(scraps.map(func(s): return ResearchManager.scrap_name(s))), injured_text
		])
		_show_fight_report(true, ["Ricompense: +%d⚙️ Leghe, +%d💾 Dati, +%d💰 Fondi" % [
			rewards.get("leghe", 0), rewards.get("dati", 0), rewards.get("fondi", 0)],
			"Rottami da analizzare in Laboratorio: %s" % ", ".join(scraps.map(func(s): return ResearchManager.scrap_name(s)))] + notes)
		return

	# Sconfitta lontano da casa: la base è al sicuro, paga la città
	if not home_attack:
		_log_event("Sconfitta! Recuperate %d Leghe dai rottami.%s" % [rewards.get("leghe", 0), injured_text])
		_show_fight_report(false, ["Recuperate %d⚙️ Leghe dai rottami." % rewards.get("leghe", 0)] + notes)
		return
	# Sconfitta in casa: il nemico arriva alla base e colpisce una stanza a caso.
	# Il Bioma attenua (Montagna) o aggrava (Stazione Spaziale) il colpo
	var damage := int(rewards.get("repair_cost", 0) * GameData.base_damage_multiplier(GameState.base_type))
	if GameState.base_graph.nodes.is_empty():
		return
	var struck := _enemy_strike(damage)
	_log_alert("Sconfitta! Recuperate %d Leghe dai rottami. Il nemico colpisce %s: ripara con un Manutentore e usa 🔧 Ripristina collegamenti.%s" % [
		rewards.get("leghe", 0), struck, injured_text])
	_show_fight_report(false, ["Recuperate %d⚙️ Leghe dai rottami." % rewards.get("leghe", 0),
		"Il nemico arriva alla base e colpisce %s: ripara con un Manutentore e usa 🔧 Ripristina collegamenti." % struck] + notes)
	GameState.room_changed.emit()


## Stato del Robot al rientro: quanti HP restano e chi lo ripara.
func _robot_damage_text() -> String:
	var robot: RobotData = GameState.robot
	if robot == null or not robot.is_damaged():
		return ""
	var text := " Robot al %d%% (%d/%d HP): " % [int(robot.integrity() * 100), robot.hp, robot.max_hp]
	var ready := resource_manager.repaired_by_next_attack()
	if ready <= robot.integrity() + 0.01:
		var idle := ProjectText.workshop_problem(resource_manager, _last_grid_report)
		return text + (idle if idle != "" else "l'Officina adesso ha altro da fare") + "."
	return text + ("l'Officina farà in tempo a ripararlo." if ready >= 1.0 else "con l'Officina di adesso, al prossimo attacco sarà circa al %d%%." % int(ready * 100))


## Com'è andata alla navicella di supporto, se è caduta.
func _support_text() -> String:
	var support: Dictionary = combat_manager.support
	if support.is_empty() or support["hp"] > 0:
		return ""
	var lost: Array = support.get("lost_loads", []).map(func(id): return SupportShip.load_name(id))
	if combat_manager.pieces_sunk > 0:
		lost.append("braccia e gambe del Modulare")
	return "🚀 Navicella di supporto abbattuta%s. %s è in salvo." % [", persi: %s" % ", ".join(lost) if not lost.is_empty() else "", support["pilot"].name]


## A ogni ciclo: annuncia la fine della riparazione del Robot.
func _check_robot_repaired() -> void:
	var robot: RobotData = GameState.robot
	if robot == null:
		return
	if _robot_was_damaged and not robot.is_damaged() and _combat_view == null:
		_log_event("🔧 Robot riparato: di nuovo al 100%.")
	_robot_was_damaged = robot.is_damaged()


# --- Rete energetica (GDD §2.2) ---

func _on_power_cycle() -> void:
	# Xeno-Biologia: prima si nutrono i Generatori, poi la rete sa quanti producono
	_on_xeno_cycle(xeno_manager.on_cycle())
	_last_grid_report = power_manager.update_grid(true)
	_report_grid_events(_last_grid_report)
	sanity_manager.on_dark_quarters(_last_grid_report["dark_quarters"])
	_on_nuclear_cycle(nuclear_manager.on_cycle())
	_on_magnetic_cycle(magnetic_manager.on_cycle())
	_on_psychic_cycle(psychic_manager.on_cycle())
	_on_quantum_cycle(quantum_manager.on_cycle())
	_on_biome_report(biome_manager.on_cycle())
	_on_world_cycle(world_manager.on_cycle(_combat_view != null))
	raid_manager.on_cycle(_combat_view != null)
	_on_prison_cycle()
	_watch_the_show()
	# Trama: il tempo che passa, morti, game over della base
	StoryManager.on_cycle()
	var deaths := _bury_dead()
	if deaths != "":
		_log_event(deaths)
	var reason := StoryManager.game_over_reason()
	if reason != "" and not game_over_dialog.visible:
		_game_over(StoryData.GAME_OVERS[reason])
	_refresh_ui(false)


# --- Progetto Finale: il Cantiere e la macchina (FinalProject) ---

var project_box := ProjectBox.new()
var forge_box := ForgeBox.new()
var parts_box := PartsBox.new()
var prison_box := PrisonBox.new()
var part_button := Button.new()
## Scene della trama che aspettano: durante uno scontro, o con un'altra finestra aperta, non si mostrano
var _waiting_scenes: Array[String] = []


## Il pulsante ☄: porta al Cantiere, o a costruirlo.
func _open_project() -> void:
	var site := FinalProject.site()
	if site == null:
		show_right_panel("build")
		_show_error(ProjectText.now(resource_manager, power_manager)["text"])
		return
	if section_view.electric:
		show_power_view(false)
	section_view.center_on(Vector2(site.position) + Vector2(RoomData.width_of(site.type) / 2.0, 0.5))
	_on_room_selected(site.id)


## Comincia o ferma la carica della macchina.
func _on_charge(on: bool) -> void:
	if not FinalProject.charge(on):
		return
	Audio.play("corrente_su" if on else "corrente_giu")
	_log_event("⚡ Comincia la carica %s: il Cantiere assorbe %d kW." % [StoryManager.the_project(1), FinalProject.CHARGE_KW] if on else
		"⚡ Carica ferma al %d%%." % int(FinalProject.progress(3) * 100.0))
	GameState.room_changed.emit()


## La dorsale proposta per la carica.
func _on_feed_line() -> void:
	if FinalProject.site() == null:
		return
	if not FinalProject.site().powered and not GameState.project["charging"]:
		_selected_room_id = FinalProject.site().id
		_on_connect_room()
		return
	var plan := power_manager.plan_feed(FinalProject.site().id, FinalProject.needed_kw())
	if plan["error"] != "":
		_refuse(plan["error"])
	else:
		power_board.lay(plan["kind"], plan["path"])


## Un ricambio del Magazzino per la stanza selezionata.
func _on_use_part() -> void:
	var room: RoomData = GameState.base_graph.nodes.get(_selected_room_id)
	var why := SpareParts.fix_error(room)
	if not damage_manager.fix_with_part(room):
		_refuse(why)
		return
	Audio.play("costruisci")
	_log_event("📦 %s: rimessa a posto con un ricambio. In Magazzino %s." % [StaffRules.room_name(room.type), SpareParts.describe()])
	_update_info_panel()


# --- La Cella e la Sala trasmissioni ---

func _on_deliver_prisoner(index: int) -> void:
	var who := Prison.name_of(Prison.held()[index]) if index < Prison.held().size() else ""
	var done := Prison.deliver(index)
	if done.is_empty():
		_refuse(Prison.deliver_error())
		return
	Audio.play("squillo_missione")
	_log_event(("🌍 L'ONU si è portata via il prigioniero (%s): +%d💰. %s" % [who, done["funds"], done["mission"]]).strip_edges())
	GameState.room_changed.emit()
	_update_info_panel()


func _on_study_prisoner(family: String) -> void:
	var why := Prison.study_error(family)
	if not Prison.study(family):
		_refuse(why)
		return
	Audio.play("assegna")
	_log_event("🔬 %s lascia il suo posto e va nella Cella: studierà il prigioniero per capire come colpire meglio %s." % [Prison.scholar().name, EnemyData.FAMILIES[family]["name"]])
	GameState.staff_changed.emit()
	_update_info_panel()


## Un ciclo di studio; quando è finito il Robot ha imparato qualcosa.
func _on_prison_cycle() -> void:
	var who := Prison.scholar()
	var done := Prison.on_cycle()
	if done == "":
		return
	Audio.play("squillo_ricerca")
	_log_alert("🔬 %s ha finito di studiare il prigioniero: da adesso il Robot fa il %d%% di danni in più contro %s. Lui è ancora nella Cella: %s." % [
		who.name if who != null else "Il Laboratorio", roundi(Prison.STUDY_BONUS * 100), EnemyData.FAMILIES[done]["name"],
		"per adesso non c'è altro da imparare, lo puoi consegnare" if Prison.to_study().is_empty() else "puoi studiarlo per un'altra famiglia, o consegnarlo"])
	GameState.room_changed.emit()
	_update_info_panel()


## Durante la diretta: se dalla Sala non parte più il segnale, non si incassa niente.
func _watch_the_show() -> void:
	if _combat_view == null or not LiveShow.is_on_air(combat_manager.live):
		return
	var why := LiveShow.signal_error()
	if why == "":
		return
	LiveShow.cut(combat_manager.live)
	Audio.play("guasto")
	_log_alert("📡 La diretta è saltata: %s. Lo scontro continua, ma non si incassa niente." % (why[0].to_lower() + why.substr(1)))


## Il Robot è rientrato: i ricambi si montano da soli, se non si è scelto di tenerli.
func _fit_parts() -> String:
	if not GameState.parts["auto"]:
		return ""
	var used := SpareParts.fit_robot()
	return "" if used == 0 else "📦 %s dal Magazzino: il Robot è già al %d%%." % ["Montato un ricambio" if used == 1 else "Montati %d ricambi" % used, int(GameState.robot.integrity() * 100)]


## L'Armeria comincia un'arma.
func _on_forge(id: String) -> void:
	var why := Armory.plan_error(id)
	if not Armory.start(id):
		_refuse(why)
		return
	Audio.play("costruisci")
	_log_event("⚔ Armeria: comincia %s." % Armory.article(id))
	_update_info_panel()


func _on_project_moved(event: String) -> void:
	var p := FinalProject.state()
	match event:
		"fatto":
			_log_event("⚙ Officina: pronto il blocco %d di %d per la macchina." % [p["blocks"] + p["stock"], FinalProject.BLOCKS])
		"blocco":
			Audio.play("costruisci")
			_log_event("🏗 Cantiere: montato il blocco %d di %d." % [p["blocks"], FinalProject.BLOCKS])
		"corpo":
			_tell("body_done")
		"studiato":
			Audio.play("squillo_ricerca")
			_log_event("🔬 I Laboratori hanno finito di studiare il nucleo: adesso i Manutentori lo montano.")
		"motore":
			_tell("engine_done")
		"pieno":
			Audio.play("corrente_su")
			_log_event("☄ La macchina è carica: puoi lanciare l'assalto finale!")
			_tell("machine_ready")
			GameState.room_changed.emit()
	_update_project_button()


## Mostra una scena appena si può.
func _tell(scene: String) -> void:
	_waiting_scenes.append(scene)
	_tell_waiting.call_deferred()


func _tell_waiting() -> void:
	if _waiting_scenes.is_empty() or _combat_view != null or _closing_view != null or _launching or story_overlay.visible or assault_panel.is_open() \
			or city_choice.is_open() or event_panel.visible or game_over_dialog.visible or _game_finished:
		return
	_show_scene(_waiting_scenes.pop_front())


func _update_project_button() -> void:
	%ProjectButton.visible = StoryManager.act() == 3 and build_toggle.visible
	if StoryManager.act() != 3:
		return
	var now := ProjectText.now(resource_manager, power_manager, _last_grid_report)
	%ProjectButton.text = "☄ %s%s · varco %s" % ["⚠ " if now["blocked"] else "",
		"Pronta!" if FinalProject.is_ready() else "%d%%" % FinalProject.percent(),
		"aperto" if GameState.story["countdown"] == 0 else "tra %d" % GameState.story["countdown"]]
	%ProjectButton.tooltip_text = "%s\n%s. %s" % [ProjectText.summary(), ProjectText.gate(), now["text"]]
	%ProjectButton.theme_type_variation = RobosawaTheme.PRIMARY_BUTTON if FinalProject.is_ready() else &""


## La scheda del Cantiere compare nell'Atto II, per tenergli il posto, e si può usare dal terzo.
func _update_site_card() -> void:
	var card: Button = %BuildPanel.get_node("Grid/BuildSite")
	card.visible = StoryManager.act() >= 2 and FinalProject.site() == null
	card.disabled = StoryManager.act() < 3
	if not card.has_meta("tip"):
		card.set_meta("tip", card.tooltip_text)
	card.tooltip_text = ("Arriva con l'Atto III: tienile libero un posto da adesso.\n" if card.disabled else "") + String(card.get_meta("tip"))


# --- Trama (GDD §6.4) e fine partita (GDD §8) ---

## Mostra una scena narrativa e mette in pausa il gioco. choices: [{ label, action }];
## senza scelte c'è solo "Continua". Il testo compare a macchina da scrivere.
func show_story(title: String, text: String, choices: Array = []) -> void:
	story_title.text = title
	story_text.text = text
	story_text.visible_ratio = 0.0
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(story_text, "visible_ratio", 1.0, text.length() / 80.0)
	for child in story_choices.get_children():
		child.queue_free()
	if choices.is_empty():
		choices = [{ "label": "Continua", "action": func(): pass }]
	for choice in choices:
		var btn := Button.new()
		btn.text = choice["label"]
		btn.pressed.connect(func():
			story_overlay.visible = false
			get_tree().paused = false
			choice["action"].call())
		story_choices.add_child(btn)
	story_overlay.visible = true
	Audio.play("squillo_dramma")
	get_tree().paused = true


## Una scena di StoryData, con i nomi di questa partita.
func _show_scene(id: String, choices: Array = []) -> void:
	var told := StoryManager.scene(id)
	show_story(told["title"], told["text"], choices)


func _play_story_scene(scene: String, victory: bool) -> void:
	match scene:
		"act2", "duel", "final_failed", "core_won", "core_lost", "body_done", "engine_done", "machine_ready":
			_show_scene(scene)
		"duel_won":
			_show_scene("duel_won", [
				{ "label": StoryManager.tell("Arresta[lo|la]"), "action": func(): _resolve_duel(false) },
				{ "label": StoryManager.tell("Recluta[lo|la]"), "action": func(): _resolve_duel(true) }])
		"ending":
			var ending := StoryManager.ending()
			show_story(ending["title"], ending["text"], [{ "label": "Fine", "action": func(): _end_game(
				"VITTORIA — %s\n%s" % [ending["title"], "Hai salvato la Terra."], true) }])
	if not victory and GameState.story.get("ending", "") == "invasione":
		_game_over(StoryData.GAME_OVERS["invasione"])


func _resolve_duel(recruit: bool) -> void:
	StoryManager.resolve_duel(recruit)
	_show_scene("act3")


## Il Black Robot è già sul posto: lasciar fare al Rivale o gareggiare.
func _ask_rival_choice() -> void:
	show_story(StoryManager.tell("{robot_nero} è già sul posto"),
		StoryManager.tell("In %s [il|la] {rivale} è arrivat[o|a] prima di te. «Torna a casa, Genesis: qui basto io.»") \
			% WorldManager.region_name(GameState.attack["targets"][0]), [
		{ "label": StoryManager.tell("Lascia fare a {cognome} (Gloria +%d)") % StoryData.GLORY_LET, "action": func():
			_log_event(StoryManager.rival_takes_attack())
			_refresh_ui() },
		{ "label": "Gareggia (nemici +20%%, bonus ×%d)" % StoryData.RACE_BONUS, "action": func():
			GameState.attack["rival_choice"] = true
			GameState.story["fight"] = StoryManager.Fight.RACE
			_on_launch() }])


## L'assalto finale parte dalla regione della base. Se il conto alla rovescia è finito l'allarme c'è già.
func _start_final_assault() -> void:
	if not GameState.attack.get("final", false):
		WorldManager.start_attack([GameState.home_region])
		GameState.attack["final"] = true
		GameState.resources_changed.emit()
	GameState.attack["seen"] = true
	_on_launch()


## Lancio annullato all'ultimo momento: se l'assalto l'avevamo scelto noi non è successo niente.
func _on_launch_cancelled() -> void:
	if FinalAssault.is_ours() and _combat_view == null:
		WorldManager.call_off()


## Prima dell'assalto, il Black Robot reclutato può tradire. Ritorna false se va mostrata
## la scena del tradimento (il lancio riprende dopo).
func _check_betrayal() -> bool:
	if not StoryManager.betrays():
		return true
	_show_scene("betrayal", [{ "label": "Lancia comunque", "action": _on_launch }])
	return false


## Chi è arrivato a 0 di Salute muore. Ritorna il testo per il giocatore.
func _bury_dead() -> String:
	var dead := StoryManager.check_deaths()
	for i in range(dead.size()):
		sanity_manager.modify_sanita(-BiomeManager.DEATH_SANITY, "morti")
	return "Morti: %s." % ", ".join(dead) if not dead.is_empty() else ""


func _end_game(text: String, victory: bool) -> void:
	# La partita è finita: non si può più continuare, il salvataggio sparisce dall'elenco
	_game_finished = true
	if save_path != "":
		SaveManager.delete_save(save_path)
	game_over_dialog.title = "Vittoria!" if victory else "Game Over"
	Audio.jingle("finale" if victory else "sconfitta")
	var stats: Dictionary = GameState.stats
	game_over_dialog.dialog_text = "%s\n\nTempo di gioco: %d min · Vittorie: %d · Sconfitte: %d\nRegioni salvate: %d · Tecnologie: %d · Personale perduto: %d" % [
		text, stats.get("cycles", 0) * ResourceManager.BASE_PRODUCTION_INTERVAL / 60,
		stats.get("victories", 0), stats.get("defeats", 0), stats.get("regions_saved", 0),
		GameState.techs.size(), stats.get("staff_lost", 0)]
	get_tree().paused = true
	game_over_dialog.popup_centered()


# --- Mappa del mondo (GDD §6.3) ---

func _open_map() -> void:
	map_panel.refresh()
	map_overlay.visible = true


## Fortezza Itinerante: la base parte verso un'altra regione.
func _on_move_base(region_id: String) -> void:
	if WorldManager.move_base(region_id):
		_log_event("La Fortezza parte verso %s: arriverà tra %d s." % [WorldManager.region_name(region_id),
			WorldManager.TRAVEL_CYCLES * ResourceManager.BASE_PRODUCTION_INTERVAL])
	map_panel.refresh()

func _on_world_cycle(report: Dictionary) -> void:
	_update_alarm.call_deferred()
	if report["funding_cut"]:
		_game_over(StoryData.GAME_OVERS["fondi"])
		return
	if report["final_missed"]:
		_game_over(StoryData.GAME_OVERS["invasione"])
		return
	if report["undefended"] != "":
		GameState.story["fight"] = StoryManager.Fight.NORMAL
	var texts: Array[String] = []
	if report["attack_started"]:
		var seen := EnemyManager.radar_level() >= EnemyManager.RADAR_FAMILY and not ["duel", "general", "final"].any(func(flag): return GameState.attack.get(flag, false))
		var names: Array = GameState.attack["targets"].map(func(t): return WorldManager.region_name(t) + (" (%s)" % EnemyManager.species(EnemyManager.encounter_at(t), t)[1] if seen else ""))
		texts.append("⚠ %s: %s! Hai %d s per lanciare il Robot%s." % [
			"IL GENERALE %s ATTACCA" % FinalProject.general_name().to_upper() if GameState.attack.get("general", false)
				else "IL VARCO SI È APERTO, L'IMPERATORE ATTACCA" if GameState.attack.get("final", false) else "ATTACCO", " e ".join(names),
			GameState.attack["countdown"] * ResourceManager.BASE_PRODUCTION_INTERVAL,
			" (%s)" % (StoryManager.tell("una la può difendere {robot_nero}") if StoryManager.ally_can_go() else "puoi difenderne una sola") if names.size() > 1 else ": ha lui il nucleo" if GameState.attack.get("general", false) else ""])
	for key in ["undefended", "mission"]:
		if report[key] != "":
			texts.append(report[key])
	if report["undefended"] != "":
		Audio.play("danno")
	if report["mission"] != "":
		Audio.play("squillo_missione" if "compiuta" in report["mission"] else "squillo_fallita" if "fallita" in report["mission"] else "telescrivente")
	if report["arrived"] != "":
		texts.append("La Fortezza è arrivata in %s." % report["arrived"])
	if not texts.is_empty():
		_log_event(" ".join(texts))
	if report["attack_started"]:
		GameState.resources_changed.emit()      # ora si sa anche chi attacca, e chi c'è già sul posto
	if report["attack_started"] and GameState.attack.get("final", false):
		_tell("gate_open" if FinalAssault.can_fire() else "gate_open_alone")
	if report["attack_started"] and GameState.home_region in GameState.attack["targets"] and FightPlan.fights_fought() >= 2:
		_vanguard_strike()
	if map_overlay.visible:
		map_panel.refresh()


## Attacco in casa: i primi caccia nemici sparano a un portello prima che il Robot parta. Si può
## aspettare che i Manutentori lo rimettano a posto, o partire com'è.
func _vanguard_strike() -> void:
	_vanguard = true
	var bay := LaunchBays.vanguard(damage_manager)
	_vanguard = false
	if bay == null:
		return
	GameState.stats["vanguards"] = int(GameState.stats.get("vanguards", 0)) + 1
	section_view.show_break(Vector2i(bay.position.x, 0))
	Audio.play("danno")
	_log_alert("💥 L'avanguardia nemica ha colpito %s: %s" % [_shaft_name(bay), "è CROLLATO. Aspetta che un Manutentore lo sgomberi, o parti senza quella navicella"
		if LaunchBays.is_broken(bay) else "chi parte di lì farà %d s di ritardo, se un Manutentore non lo ripara prima" % int(LaunchBays.delay(bay))])
	_refresh_ui()


# --- Incursioni nella base ---

var raid_panel := RaidPanel.new()
const RAID_SOUNDS := { "guardia": "pistola", "torretta": "laser", "alieno": "laser_nemico" }


func _connect_raids() -> void:
	%MapStage.add_child(raid_panel)
	%MapStage.move_child(raid_panel, status_box.get_index())
	raid_panel.look_requested.connect(func(): section_view.center_on(section_view.raid_spot()))
	raid_manager.announced.connect(_on_raid_announced)
	raid_manager.entered.connect(func():
		Audio.play("esplosione_grande")
		for gate: Dictionary in RaidManager.gates():
			section_view.show_break(gate["entry"])
		if link_bar.visible:
			_stop_building()             # da adesso i lavori sono fermi
		_log_alert("👾 GLI INTRUSI SONO ENTRATI %s!" % RaidManager.floors("dal piano", "dai piani")))
	raid_manager.fired.connect(func(who, from, to):
		section_view.show_shot(who, from, to)
		var sound: String = RAID_SOUNDS[who]
		Audio.play(sound, -6.0))
	raid_manager.unit_killed.connect(func(unit):
		section_view.show_fall(unit)
		Audio.play("esplosione", -4.0)
		if unit["loot"] > 0:
			_show_error("Bottino recuperato: +%d%s" % [unit["loot"], RaidManager.resource_icon(GameState.raid["res"])]))
	raid_manager.captured.connect(func(unit: Dictionary, guard: StaffData):
		Audio.play("catena")
		_log_event("⛓ %s ha preso vivo un %s, e lo porta nella Cella." % [guard.name, RaidManager.KINDS[unit["kind"]]["name"]]))
	raid_manager.jailed.connect(func(unit: Dictionary):
		Audio.play("porta_blindata", 0.0, 1.0, 0.6)
		_log_alert("⛓ Un %s è nella Cella. Decidi che cosa farne: l'ONU lo paga, oppure lo si studia. Finché è qui, la prossima squadra viene a liberarlo." % RaidManager.KINDS[unit["kind"]]["name"])
		_update_info_panel())
	raid_manager.slipped.connect(func(unit: Dictionary):
		_log_alert("⛓ Il prigioniero si è liberato, e scappa: un %s." % RaidManager.KINDS[unit["kind"]]["name"]))
	raid_manager.cell_dark.connect(func():
		Audio.play("corrente_giu")
		_log_alert("⚠ La Cella è senza corrente: la serratura tiene ancora qualche secondo, poi si apre!"))
	raid_manager.broke_out.connect(func(gone: int):
		Audio.play("sirena")
		_log_alert("👾 LA CELLA SI È APERTA: %s" % ("il prigioniero scappa verso l'uscita, fermatelo!" if gone == 0 else "il prigioniero è già fuori dalla base." if gone == 1 else "i prigionieri sono già fuori dalla base."))
		_update_info_panel())
	raid_manager.guard_down.connect(func(s: StaffData):
		_log_alert("🩹 %s è troppo ferito e si ritira." % (s.name if s.id >= 0 else "Un soldato")))
	raid_manager.job_done.connect(func(text):
		Audio.play("danno")
		_log_alert(text))
	raid_manager.finished.connect(_on_raid_finished)
	damage_manager.defense_broken.connect(func(cell: Vector2i, kind: String):
		section_view.show_break(cell)
		Audio.play("danno", -4.0)
		_log_alert("💥 %s al piano %d: la ripara un Manutentore." % [
			"Sfondata una porta blindata" if kind == Defenses.DOOR else "Distrutta una torretta", -cell.y]))
	section_view.raider_clicked.connect(func(unit: Dictionary):
		GameState.raid["focus"] = -1 if GameState.raid["focus"] == unit["id"] else unit["id"]
		Audio.play("mira_ok", -6.0))


## La trivella si fa sentire. La prima volta, e quando vengono per la macchina, si spiega che cosa
## sta per succedere.
func _on_raid_announced() -> void:
	Audio.play("sirena")
	Audio.play("trivella", 0.0, 1.0, 1.2)
	if not GameState.base_graph.defenses.is_empty():
		Audio.play("porta_blindata", 0.0, 1.0, 0.6)
	section_view.raid_routes = raid_manager.routes()
	var raid: Dictionary = GameState.raid
	_log_alert("👾 %s %s: arriva%s tra %d s." % ["ASSEDIO! Due trivelle aliene puntano" if RaidManager.is_siege() else "Una trivella aliena punta",
		RaidManager.floors("il piano", "i piani"), "no" if RaidManager.is_siege() else "", raid["left"]])
	if RaidManager.is_siege():
		Audio.play("trivella", -2.0, 0.85, 2.4)
		_tell("siege_soldiers" if StoryManager.sends_soldiers() else "siege")
	elif RaidManager.on_machine():
		if GameState.stats["machine_raids"] == 1:
			_tell("machine_raid")
	elif GameState.stats.get("raids", 0) == 1 and UiSettings.advice:
		show_story(StoryData.RAID["title"], StoryData.RAID["text"] % int(raid["left"]))


func _on_raid_finished(report: Dictionary) -> void:
	var parts: Array[String] = []
	if report["killed"] > 0:
		parts.append("%d eliminat%s (+%d💾 +%d⚙️ dalle loro armi)" % [report["killed"], "o" if report["killed"] == 1 else "i", report["dati"], report["leghe"]])
	if report["captured"] > 0:
		parts.append("%d pres%s viv%s" % [report["captured"], "o" if report["captured"] == 1 else "i", "o" if report["captured"] == 1 else "i"])
	if report["escaped"] > 0:
		parts.append("%d fuggit%s" % [report["escaped"], "o" if report["escaped"] == 1 else "i"])
	if report["freed"] > 0:
		parts.append("hanno liberato %s" % ("il prigioniero" if report["freed"] == 1 else "i prigionieri"))
	if report["stolen"] > 0:
		parts.append("rubati %d%s" % [report["stolen"], RaidManager.resource_icon(report["res"])])
	if not report["scrap"].is_empty():
		parts.append("dalla trivella: %s" % ResearchManager.scrap_name(report["scrap"]))
	if report["goal"] == "fuga":
		var back: bool = report["escaped"] == 0
		if back:
			Audio.play("squillo_missione")
		_log_event("👾 %s: %s." % ["Fuga finita" if back else "È riuscito a scappare", ", ".join(parts)])
		GameState.room_changed.emit()
		return
	var repelled: bool = not report["done"] or report["goal"] == "furto" and report["stolen"] == 0
	var text := "👾 %s: %s." % [("Assedio respinto" if repelled else "Assedio finito") if report["siege"] else "Incursione respinta" if repelled else "Incursione finita",
		", ".join(parts)]
	if report["done"]:
		_log_event(text)
	else:
		Audio.play("squillo_missione")
		_log_event(text)
	GameState.room_changed.emit()


# --- Nemesi (GDD §1.1) ---

## Conseguenze a fine scontro delle nemesi che colpiscono la base. Ritorna il testo.
func _nemesis_aftermath() -> String:
	var texts: Array[String] = []
	var room_ids: Array = GameState.base_graph.nodes.keys()
	if combat_manager.base_hits > 0 and not room_ids.is_empty():
		var hit_id: int = room_ids[randi() % room_ids.size()]
		var room_name := _room_name(hit_id)
		damage_manager.apply_damage_to_room(hit_id, combat_manager.base_hits, "teletrasporto nemico")
		texts.append("I Viaggiatori si sono teletrasportati nella base: %s colpita (%d danni)." % [room_name, combat_manager.base_hits])
		combat_manager.base_hits = 0
	if combat_manager.encounter.get("ability", "") == "sciame" and not room_ids.is_empty():
		var nest: RoomData = GameState.base_graph.nodes[room_ids[randi() % room_ids.size()]]
		nest.infested = true
		texts.append("Lo Sciame ha deposto le uova in %s: infestazione!" % _room_name(nest.id))
	if not texts.is_empty():
		GameState.room_changed.emit()
	return " ".join(texts)


# --- Ricerca (GDD §6.2) ---

func _open_research() -> void:
	research_panel.refresh()
	research_overlay.visible = true


func _on_research_started(tech_id: String) -> void:
	if ResearchManager.start(tech_id):
		_show_error("🔬 Analisi avviata: %s" % TechData.TECHS[tech_id]["name"])
	research_panel.refresh()
	_refresh_ui()


# --- Eventi tra il personale (GDD §4.5) ---

## Mostra l'evento e mette in pausa il gioco finché non si sceglie una risposta.
func show_staff_event(event: Dictionary) -> void:
	event_title.text = event["title"]
	event_text.text = event["text"]
	UiBits.clear(%EventFaces)
	for person: StaffData in event["staff"]:
		%EventFaces.add_child(UiBits.named_portrait(person, 80.0))
	for child in event_choices.get_children():
		child.queue_free()
	for choice in event["options"]:
		var option: Dictionary = event["options"][choice]
		var btn := Button.new()
		btn.text = "%s — %s" % [option["label"], option["effect"]]
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.disabled = not StaffEventsManager.is_affordable(event, choice)
		btn.pressed.connect(_on_staff_event_choice.bind(event, choice))
		event_choices.add_child(btn)
	event_panel.visible = true
	Audio.play("squillo_evento")
	for i in event["staff"].size():
		Audio.say(event["staff"][i], "allarme", 1.0 + i * 0.8)
	get_tree().paused = true


func _on_staff_event_choice(event: Dictionary, choice: StaffEventsManager.Choice) -> void:
	event_panel.visible = false
	get_tree().paused = false
	_log_event(staff_events_manager.resolve(event, choice))


# --- Pericoli dei Biomi ---

func _on_biome_report(report: Dictionary) -> void:
	if not report["dead"].is_empty():
		_log_alert("💨 DECOMPRESSIONE in %s! Morti: %s." % [", ".join(report["breached"]), ", ".join(report["dead"])])
	elif not report["breached"].is_empty():
		_log_alert("💨 DECOMPRESSIONE in %s: stanza inagibile, ripara con un Manutentore." % ", ".join(report["breached"]))
	elif report["earthquake"] != "":
		_log_alert("🌍 TERREMOTO! Colpita %s (−%d HP, e meno alle stanze vicine): per ripararla in fretta assegnale un Manutentore." % [
			report["earthquake"], BiomeManager.EARTHQUAKE_DAMAGE])
	elif not report["flooded"].is_empty():
		_log_alert("🌊 ALLAGAMENTO in %s! Manda un Manutentore o usa le pompe (%d💰)." % [
			", ".join(report["flooded"]), BiomeManager.PUMP_COST])
	elif not report["drained"].is_empty():
		_log_event("🌊 Svuotata: %s" % ", ".join(report["drained"]))
	elif not report["sealed"].is_empty():
		_log_event("💨 Falla chiusa: %s" % ", ".join(report["sealed"]))


func _on_pump() -> void:
	if not GameState.base_graph.nodes.has(_selected_room_id):
		return
	if error_handler.check_build_resources(BiomeManager.PUMP_COST, "fondi"):
		biome_manager.pump(_selected_room_id)


# --- Tesi Quantistica: anomalie ---

func _on_quantum_cycle(report: Dictionary) -> void:
	if report["anomaly"] == QuantumManager.Anomaly.TELETRASPORTO:
		_log_event("⚛ ANOMALIA: %s! Controlla collegamenti e reti elettriche." % report["text"])
	elif report["anomaly"] == QuantumManager.Anomaly.GRAVITA:
		_log_event("⚛ ANOMALIA: %s. Il personale si stanca e lo Scramble Time raddoppia." % report["text"])


# --- Tesi Psicotronica: relax e follia ---

func _on_psychic_cycle(report: Dictionary) -> void:
	if not report["outbursts"].is_empty():
		_log_alert("🌀 FOLLIA! %s. Mandalo al Bar finché lo Stress non scende a %d." % [
			"; ".join(report["outbursts"]), PsychicManager.RECOVERY_STRESS])
	elif not report["recovered"].is_empty():
		_log_event("🌀 Torna lucido: %s" % ", ".join(report["recovered"]))


# --- Tesi Xeno-Biologia: Biomassa e infestazioni ---

func _on_xeno_cycle(report: Dictionary) -> void:
	if not report["infested"].is_empty():
		_log_event("🐛 INFESTAZIONE in %s! Assegna un Addetto Sicurezza o disinfesta (%d💰)." % [
			", ".join(report["infested"]), XenoManager.PEST_CONTROL_COST])
	elif not report["starving"].is_empty():
		var starving: Array = report["starving"]
		_log_event("🧬 Biomassa finita: %s a digiuno, %s. Costruisci o potenzia le Serre." % [
			", ".join(starving), "non produce" if starving.size() == 1 else "non producono"])
	elif not report["cleaned"].is_empty():
		_log_event("🐛 Bonificata: %s" % ", ".join(report["cleaned"]))
	if not report["infested"].is_empty() or not report["cleaned"].is_empty():
		GameState.room_changed.emit()
		GameState.staff_changed.emit()


func _on_pest_control() -> void:
	if not GameState.base_graph.nodes.has(_selected_room_id):
		return
	if error_handler.check_build_resources(XenoManager.PEST_CONTROL_COST, "fondi"):
		xeno_manager.pest_control(_selected_room_id)


# --- Tesi Magnetica: tempeste e polarità ---

func _on_magnetic_cycle(report: Dictionary) -> void:
	if report["flipped"] != "":
		_log_event("🧲 TEMPESTA MAGNETICA! Il polo di %s si è invertito: controlla le coppie N–S." % report["flipped"])
	elif report["warning"] == MagneticManager.storm_warning():
		_log_event("🧲 Tempesta magnetica in arrivo tra %d s: un Generatore invertirà il polo." % (
			report["warning"] * ResourceManager.BASE_PRODUCTION_INTERVAL))


func _on_flip_polarity() -> void:
	if not GameState.base_graph.nodes.has(_selected_room_id):
		return
	if error_handler.check_build_resources(MagneticManager.FLIP_COST):
		base_manager.flip_polarity(_selected_room_id)


# --- Tesi Nucleare: Scorie (GDD §1.1) ---

func _on_nuclear_cycle(report: Dictionary) -> void:
	if report["meltdown"]:
		_log_alert("☢ MELTDOWN! Esplode %s: tutto il personale è ferito e la Sanità crolla. Smaltisci le Scorie!" % (
			report["meltdown_room"] if report["meltdown_room"] != "" else "il reattore"))
	elif report["radiation"] and not error_label.text.begins_with("BLACKOUT"):
		_show_error("☢ Radiazioni: %d Scorie nella base. Il personale perde Salute: costruisci Depositi o smaltiscile." % GameState.scorie)
	if report["radiation"]:
		GameState.staff_changed.emit()   # Salute e Stress del personale cambiati
	GameState.resources_changed.emit()


func _on_emergency_disposal() -> void:
	if GameState.scorie <= 0:
		return
	if error_handler.check_build_resources(NuclearManager.EMERGENCY_COST, "fondi"):
		nuclear_manager.emergency_disposal()
		_update_waste_label()


func _update_waste_label() -> void:
	var nuclear := nuclear_manager.is_active()
	waste_label.visible = nuclear
	dispose_button.visible = nuclear
	if not nuclear:
		return
	var net := nuclear_manager.get_production() - nuclear_manager.get_disposal()
	waste_label.text = "☢ SCORIE: %d (%s%d per ciclo)" % [GameState.scorie, "+" if net >= 0 else "", net]
	if GameState.scorie >= NuclearManager.MELTDOWN_THRESHOLD:
		waste_label.text += "\nRischio meltdown: %d%% per ciclo" % int(nuclear_manager.meltdown_chance() * 100)
		waste_label.add_theme_color_override("font_color", UiPalette.DANGER)
	elif GameState.scorie >= NuclearManager.RADIATION_THRESHOLD:
		waste_label.text += "\nRadiazioni!"
		waste_label.add_theme_color_override("font_color", UiPalette.WARNING)
	else:
		waste_label.remove_theme_color_override("font_color")
	dispose_button.text = "☢ Smaltisci %d Scorie (%d💰)" % [NuclearManager.EMERGENCY_BATCH, NuclearManager.EMERGENCY_COST]
	dispose_button.disabled = GameState.scorie <= 0


var _burned_wires := 0


func _report_burned_wires() -> void:
	_log_event("🔌 %s: la ripara un Manutentore, o rifalla dall'impianto (E)" % (
		"Bruciata una canalina" if _burned_wires == 1 else "Bruciate %d canaline" % _burned_wires))
	_burned_wires = 0


## Avvisa delle stanze appena saltate nel blackout.
func _report_grid_events(report: Dictionary) -> void:
	if report["surged"].is_empty() and report["boxes_blown"].is_empty():
		return
	var parts: Array[String] = []
	for cell: Vector2i in report["boxes_blown"]:
		parts.append("il ramo oltre la scatola al piano %d (fusibile saltato)" % -cell.y)
	for id in report["surged"]:
		parts.append("%s (sovratensione, -%d HP%s)" % [_room_name(id), PowerManager.SURGE_DAMAGE,
			_injury_text(wellbeing_manager.on_room_hit(id, WellbeingManager.SURGE_INJURY))])
	var advice := "Costruisci Accumulatori per la notte" if GameState.energy_type == GameData.EnergyType.FOTONICA and not GameState.is_daytime() \
		else "Potenzia o aggiungi Generatori, o spegni qualche stanza"
	if report["load"] <= report["capacity"] and "linea" in report["why"].values():
		advice = "I kW ci sono, ma la linea non li regge: rinforzala con una dorsale o tirane un'altra (🔌)"
	Audio.play("corrente_giu")
	Audio.play("guasto", 0.0, 1.0, 0.25)
	_log_alert("BLACKOUT! Carico %.0f kW su %.0f: saltano %s. %s." % [
		report["load"], report["capacity"], ", ".join(parts), advice
	])


## ", feriti: Koji, Rei" se qualcuno era nella stanza colpita.
func _injury_text(hurt: Array[StaffData]) -> String:
	if hurt.is_empty():
		return ""
	return ", feriti: " + ", ".join(hurt.map(func(s): return s.name))


func _room_name(id: int) -> String:
	return RoomData.RoomType.keys()[GameState.base_graph.nodes[id].type].capitalize()


func _on_power_toggle() -> void:
	var graph: BaseGraph = GameState.base_graph
	if not graph.nodes.has(_selected_room_id):
		return
	base_manager.set_room_active(_selected_room_id, not graph.nodes[_selected_room_id].is_active)
	Audio.play("corrente_su" if graph.nodes[_selected_room_id].is_active else "corrente_giu", -4.0)


## Il segnale appeso nella stanza per ogni stato della corrente che non sia quello normale
const _POWER_SIGNS := {"⏻": "spento", "⛔": "fusibile", "❌": "senza_cavo", "⚫": "buio", "🔋": "batteria"}


## Stato elettrico di una stanza per la griglia e il pannello informazioni.
func _power_status(id: int) -> String:
	var graph: BaseGraph = GameState.base_graph
	var room: RoomData = graph.nodes[id]
	if not room.is_active:
		return "⏻"   # spenta dal pannello
	if room.on_battery:
		return "🔋"   # staccata dai Generatori, la tiene accesa un Accumulatore
	match _last_grid_report.get("why", {}).get(id, ""):
		"fusibile":
			return "⛔"   # il fusibile del suo ramo è saltato
		"interruttore":
			return "⏻"   # il suo ramo è spento dalla scatola
	if not _last_grid_report.get("connected", {}).has(id):
		return "❌"   # nessuna canalina verso un Generatore
	if not room.powered:
		return "⚫"   # blackout
	return "⚡"


func _update_grid_label() -> void:
	var report := _last_grid_report
	var overload: bool = report.get("load", 0.0) > report.get("capacity", 0.0)
	grid_label.text = "RETE ENERGETICA: %.0f / %.0f kW" % [report.get("load", 0.0), report.get("capacity", 0.0)]
	grid_label.text += "\nConsumo delle stanze: %.1f ⚡ per ciclo" % ResourceManager.total_upkeep()
	if not resource_manager.unpaid_rooms.is_empty():
		grid_label.text += "\n⚡ ENERGIA ESAURITA: %d stanze al buio" % resource_manager.unpaid_rooms.size()
	if not report.get("blackout", []).is_empty():
		var dark: int = report["blackout"].size()
		grid_label.text += "\nBlackout: %s al buio" % ("1 stanza" if dark == 1 else "%d stanze" % dark)
	var why: Array = report.get("why", {}).values()
	var backed: int = GameState.base_graph.nodes.values().filter(func(r): return r.on_battery).size()
	if backed > 0:
		grid_label.text += "\n🔋 Staccate dai Generatori, vanno ad Accumulatori: %d" % backed
	if why.has("fusibile"):
		grid_label.text += "\n🧯 Fusibile saltato: %d stanze al buio" % why.count("fusibile")
	if why.has("staccata"):
		grid_label.text += "\n🔌 Stanze non collegate: %d" % why.count("staccata")
	if why.has("linea"):
		grid_label.text += "\n🔌 Linee che non reggono: %s al buio" % ("1 stanza" if why.count("linea") == 1 else "%d stanze" % why.count("linea"))
	for lab_id in GameState.research:
		grid_label.text += "\n🔬 %s: %d%%" % [TechData.TECHS[GameState.research[lab_id]["tech"]]["name"],
			int(ResearchManager.progress_ratio(lab_id) * 100)]
	if QuantumManager.is_active():
		var spread := QuantumManager.energy_spread()
		grid_label.text += "\n⚛ Anomalie: %d%% per ciclo | Energia %d%%–%d%%" % [
			int(round(QuantumManager.anomaly_chance() * 100)), int(round((1.0 - spread) * 100)), int(round((1.0 + spread) * 100))]
		if QuantumManager.is_gravity_inverted():
			grid_label.text += "\n⚛ Gravità invertita ancora per %d s" % (GameState.gravity_cycles * ResourceManager.BASE_PRODUCTION_INTERVAL)
	if PsychicManager.is_active():
		var capacity := PsychicManager.relax_capacity()
		grid_label.text += "\n🌀 Relax: Bar per %d persone su %d%s" % [capacity, GameState.staff.size(),
			"" if PsychicManager.is_relaxed() else " — TENSIONE PSICHICA!"]
	if XenoManager.is_active():
		var net := XenoManager.get_production() - XenoManager.get_consumption()
		grid_label.text += "\n🧬 Biomassa: %d (%s%d per ciclo)" % [GameState.biomassa, "+" if net >= 0 else "", net]
	if MagneticManager.is_active() and GameState.storm_countdown > 0:
		grid_label.text += "\n🧲 Tempesta magnetica tra %d s" % (GameState.storm_countdown * ResourceManager.BASE_PRODUCTION_INTERVAL)
	if report.get("battery_max", 0.0) > 0.0:
		var flow: float = report["battery_flow"]
		grid_label.text += "\n🔋 Accumulatori: %.0f / %.0f (%s)" % [report["battery_charge"], report["battery_max"],
			"in carica +%.0f kW" % flow if flow > 0.0 else ("eroga %.0f kW" % -flow if flow < 0.0 else "fermi")]
	_market_warns = overload or not why.is_empty()
	_name_market()
	if _market_warns:
		power_toggle.add_theme_color_override("font_color", UiPalette.WARNING)
	else:
		power_toggle.remove_theme_color_override("font_color")
	if overload:
		grid_label.add_theme_color_override("font_color", UiPalette.DANGER)
	else:
		grid_label.remove_theme_color_override("font_color")


# --- Stipendi, Sanità Mentale e Game Over ---

func _on_payroll(paid: bool) -> void:
	if not paid:
		_log_event("Fondi insufficienti: %d persone non pagate scioperano! La Sanità Mentale cala finché non torni a pagarle" % GameState.unpaid_staff.size())
	sanity_manager.on_cycle(paid)
	loyalty_manager.on_cycle(paid)
	var quarrels := relations_manager.on_cycle()
	if not quarrels.is_empty():
		_log_event("💢 Rancore: %s" % ", ".join(quarrels))
	# Gli orari: ognuno va dove deve essere a quest'ora
	shift_manager.on_cycle()
	var social := wellbeing_manager.on_cycle(paid)
	trauma_manager.on_cycle()
	for tech_id in research_manager.on_cycle():
		Audio.play("squillo_ricerca")
		_log_event("🔬 Tecnologia sbloccata: %s — %s" % [TechData.TECHS[tech_id]["name"], TechData.TECHS[tech_id]["effect"]])
	if research_overlay.visible:
		research_panel.refresh()
	if not social["learned"].is_empty():
		_log_event("📚 " + "; ".join(social["learned"]))
	elif not social["worn_out"].is_empty():
		_log_event("💤 %s non si regge in piedi e va a dormire: troppe ore di lavoro e poco sonno" % ", ".join(social["worn_out"]))
	elif not social["overindulging"].is_empty():
		_log_event("🍺 %s al Bar da troppe ore: comincia a perdere Salute" % ", ".join(social["overindulging"]))
	sanity_manager.on_staff_stress(wellbeing_manager.average_stress())
	# Eventi tra il personale: niente durante un combattimento o con un altro evento aperto
	if _combat_view == null and not event_panel.visible and not sanity_manager.is_mutiny():
		var event := staff_events_manager.on_cycle()
		if not event.is_empty():
			show_staff_event(event)


## Sanità Mentale a 0: il personale si ammutina e la partita finisce.
func _on_mutiny() -> void:
	_game_over(StoryData.GAME_OVERS["ammutinamento"])


func _game_over(text: String) -> void:
	_end_game(text, false)


func _on_game_over_confirmed() -> void:
	get_tree().paused = false
	_go_to(MENU_SCENE)


func _update_tutorial_panel() -> void:
	if tutorial_manager.is_complete():
		return
	var at := tutorial_manager.progress()
	tutorial_panel.show_guide("TUTORIAL %d DI %d — %s" % [at[0], at[1], tutorial_manager.get_title()],
		tutorial_manager.get_current_instruction(), tutorial_manager.get_explanation(), tutorial_manager.get_page(),
		tutorial_manager.is_info(), "Salta tutorial")


func _on_tutorial_completed() -> void:
	tutorial_panel.visible = false
	_show_error(tutorial_manager.get_current_instruction())


## «Ho capito»: avanti col tutorial, o il consiglio è letto.
func _on_guide_ok() -> void:
	if tutorial_manager.is_complete():
		advisor.dismiss()
	else:
		tutorial_manager.acknowledge()


## Un consiglio dell'assistente usa lo stesso pannello del tutorial ({} lo chiude).
func _on_advice(advice: Dictionary) -> void:
	if not tutorial_manager.is_complete():
		return
	tutorial_panel.visible = not advice.is_empty()
	if advice.is_empty():
		return
	Audio.play("apri")
	tutorial_panel.show_guide("CONSIGLIO — " + advice["title"], "", advice["text"], advice["page"], true, "Niente consigli")


## Mentre si legge il manuale il tempo della base si ferma, e poi riprende com'era.
var _paused_by_manual := false


func _close_manual() -> void:
	manual.visible = false
	if _paused_by_manual:
		_paused_by_manual = false
		set_time_paused(false)


func _open_manual(page: String = "") -> void:
	if not manual.visible and not time_paused:
		_paused_by_manual = true
		set_time_paused(true)
	manual.grid = _last_grid_report
	manual.show_page(page if page != "" else manual.current)
	manual.move_to_front()


## Gli orari di tutti, o di una persona: come il manuale, mentre si decide il tempo si ferma.
func open_schedule(staff: StaffData = null) -> void:
	if not schedule_panel.visible and not time_paused:
		_paused_by_manual = true
		set_time_paused(true)
	schedule_panel.open(staff)
	schedule_panel.move_to_front()


func _close_schedule() -> void:
	schedule_panel.visible = false
	if _paused_by_manual:
		_paused_by_manual = false
		set_time_paused(false)


## Che cosa indicare sullo schermo per il passo del tutorial (null se niente).
func _guide_target() -> Control:
	if tutorial_manager.is_complete() or not tutorial_panel.visible or section_view.is_building() or section_view.electric or _assigning != null \
			or manual.visible or schedule_panel.visible or _combat_view != null or story_overlay.visible:
		return null
	var step := tutorial_manager.current_step
	var build := func(button: String) -> Control:
		return %BuildPanel.get_node("Grid/" + button) if right_panel == "build" else build_toggle
	match step:
		TutorialManager.TutorialStep.WELCOME, TutorialManager.TutorialStep.ECONOMY:
			return hud.leghe_label
		TutorialManager.TutorialStep.WIRING:
			return connect_button if room_box.visible and connect_button.visible else null
		TutorialManager.TutorialStep.BUILD_POWER, TutorialManager.TutorialStep.GRID:
			if room_box.visible and connect_button.visible:
				return connect_button
			return build.call("BuildGenerator")
		TutorialManager.TutorialStep.BUILD_ROOMS:
			var missing := tutorial_manager.get_missing_rooms()
			return build.call({ RoomData.RoomType.LABORATORIO: "BuildLab", RoomData.RoomType.FONDERIA: "BuildFoundry",
				}.get(missing[0] if not missing.is_empty() else -1, "BuildLab"))
		TutorialManager.TutorialStep.BUILD_HANGARS:
			var hangars := tutorial_manager.get_missing_hangars()
			return build.call("BuildHangar" if RoomData.RoomType.HANGAR in hangars else "BuildShipHangar")
		TutorialManager.TutorialStep.BUILD_QUARTERS:
			return build.call("BuildQuarters")
		TutorialManager.TutorialStep.BUILD_THESIS_ROOM:
			for button_name in _BUILD_BUTTONS:
				if BUILD_TYPES[_BUILD_BUTTONS[button_name]] == GameData.THESIS_ROOMS.get(GameState.energy_type, -1):
					return build.call(button_name)
		TutorialManager.TutorialStep.RECRUIT_PILOTS, TutorialManager.TutorialStep.ASSIGN_PILOTS, \
				TutorialManager.TutorialStep.ASSIGN_LAUNCH_CREW, TutorialManager.TutorialStep.STAFF_ROOMS:
			return null if staff_panel.visible else staff_toggle
		TutorialManager.TutorialStep.DEFENSE:
			return hud.map_button
		TutorialManager.TutorialStep.GROWTH:
			return hud.manual_button
	return null


# --- Salvataggio automatico ---

func _start_autosave() -> void:
	var timer := Timer.new()
	timer.name = "AutosaveTimer"
	timer.wait_time = AUTOSAVE_CHECK_SECONDS
	timer.timeout.connect(func():
		if _autosave_dirty:
			save_game())
	add_child(timer)
	timer.start()
	# Le azioni del giocatore e gli eventi della partita segnano che c'è da salvare
	GameState.room_changed.connect(_mark_unsaved)
	GameState.staff_changed.connect(_mark_unsaved)


func _mark_unsaved() -> void:
	_autosave_dirty = true


## Salva la partita nel suo file. Non salva durante un combattimento, a partita finita o
## senza file (test, simulatore). Ritorna se ha salvato.
func save_game() -> bool:
	if save_path == "" or _combat_view != null or _game_finished:
		return false
	if save_manager.save_game(save_path) != OK:
		_show_error("Errore: impossibile salvare la partita")
		return false
	_autosave_dirty = false
	_cycles_since_autosave = 0
	hud.show_saved()
	return true


## Ricarica la partita dal suo file (i test la usano per verificare il salvataggio).
## Ritorna false lasciando la partita corrente intatta se il file manca o è danneggiato.
func load_saved_game() -> bool:
	if _combat_view != null:
		_show_error("Non puoi caricare durante un combattimento")
		return false
	var err := save_manager.load_game(save_path)
	if err == ERR_FILE_NOT_FOUND:
		_show_error("Nessuna partita salvata")
		return false
	if err == ERR_FILE_UNRECOGNIZED:
		_show_error(SaveManager.OLD_VERSION_MESSAGE)
		return false
	if err != OK:
		_show_error("Il salvataggio è danneggiato e non può essere caricato")
		return false
	return true


# --- UI ---

## update_grid: ricalcola la rete energetica (stanze costruite, spente, danneggiate).
func _refresh_ui(update_grid: bool = true) -> void:
	# Il controllo della struttura qui sotto può cambiare le stanze e richiamare
	# questa funzione: il ridisegno lo fa una volta sola la chiamata esterna
	if _checking_structure:
		return
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return

	if update_grid:
		_last_grid_report = power_manager.update_grid()
		_report_grid_events(_last_grid_report)
		# Dopo ogni danno: allagamenti e decompressione scattano subito
		_checking_structure = true
		_on_biome_report(biome_manager.check_structure())
		_checking_structure = false

	_update_grid_label()
	_update_waste_label()
	_update_project_button()
	_update_site_card()

	var signs := {}
	for id in graph.nodes:
		signs[id] = _room_signs(id)
	section_view.power_report = _last_grid_report
	if RaidManager.coming():
		section_view.raid_routes = raid_manager.routes()     # una porta in più può far cambiare strada
	section_view.refresh(signs, _selected_room_id)
	power_board.refresh()
	elevator_button.disabled = not ResearchManager.has(BaseLayout.ELEVATOR_TECH)

	_update_info_panel()


## I segnali da appendere nella stanza (SectionView.SIGN_NAMES), dal più importante; nessuno
## se è tutto in ordine.
func _room_signs(id: int) -> Array[String]:
	var room: RoomData = GameState.base_graph.nodes[id]
	var found: Array[String] = []
	if room.breached:
		found.append("aria")
	if room.flooded:
		found.append("acqua")
	if room.infested:
		found.append("parassiti")
	if room.hp < room.max_hp:
		found.append("danno")
	if XenoManager.is_active() and room.type == RoomData.RoomType.GENERATORE and not room.fed:
		found.append("fame")
	if _POWER_SIGNS.has(_power_status(id)):
		found.append(_POWER_SIGNS[_power_status(id)])
	if not StaffRules.is_staffed(room):
		found.append("senza_personale")
	elif StaffRules.is_idle(room):
		found.append("fuori_turno")
	if LaunchBays.is_broken(room):
		found.append("pozzo")
	if MagneticManager.is_interfered(id):
		found.append("interferenza")
	if MagneticManager.is_active() and room.type == RoomData.RoomType.GENERATORE:
		found.append("polo_n" if room.polarity == MagneticManager.Pole.NORD else "polo_s")
	return found


func _update_info_panel() -> void:
	var graph: BaseGraph = GameState.base_graph
	room_box.visible = graph != null and graph.nodes.has(_selected_room_id)
	if graph == null or not graph.nodes.has(_selected_room_id):
		_selected_room_id = -1
		staff_panel.set_target_room("")
		info_label.text = "Seleziona una stanza"
		upgrade_button.disabled = true
		tube_button.disabled = true
		restore_button.disabled = true
		power_toggle_button.disabled = true
		polarity_button.visible = false
		pest_control_button.visible = false
		pump_button.visible = false
		part_button.visible = false
		demolish_button.disabled = true
		return

	tube_button.disabled = not ResearchManager.has(BaseLayout.TUBE_TECH) or BaseLayout.has_tube(_selected_room_id)
	var missing := base_manager.missing_links(_selected_room_id)
	restore_button.disabled = missing["corridors"] + missing["cables"] == 0
	restore_button.text = "🔧 Ripristina collegamenti" if restore_button.disabled else \
		"🔧 Ripristina %d porte e %d attacchi (%d⚙️ + %d⚡)" % [missing["corridors"], missing["cables"],
		5 * missing["corridors"] + 3 * missing["cables"], 2 * missing["cables"]]

	var room: RoomData = graph.nodes[_selected_room_id]
	var type_name: String = RoomData.RoomType.keys()[room.type].capitalize()
	staff_panel.set_target_room(SectionView._room_name(room.type))

	var here := staff_manager.get_staff_in_room(_selected_room_id)
	UiBits.clear(%RoomStaff)
	for s in here:
		%RoomStaff.add_child(UiBits.named_portrait(s))

	var passages := {}
	for edge in graph.get_edges_for_node(_selected_room_id):
		if edge["type"] == "corridoio":
			var kind: String = edge.get("kind", BaseGraph.PORTA)
			passages[kind] = passages.get(kind, 0) + 1
	var passage_parts := []
	for kind in BaseLayout.PASSAGE_NAMES:
		if passages.has(kind):
			passage_parts.append("%d %s" % [passages[kind], (BaseLayout.PASSAGE_NAMES if passages[kind] == 1 else BaseLayout.PASSAGE_PLURALS)[kind].to_lower()])
	var doors := graph.doors_of(_selected_room_id).size()
	if doors > 0:
		var reached := graph.network_links(_selected_room_id).size()
		passage_parts.append("%d %s sui corridoi (%s)" % [doors, "uscita" if doors == 1 else "uscite",
			"nessun'altra stanza in fondo" if reached == 0 else "verso 1 stanza" if reached == 1 else "verso %d stanze" % reached])
	var passage_text := ", ".join(passage_parts) if not passage_parts.is_empty() else "nessuno"

	var production := resource_manager.calculate_room_production(_selected_room_id)
	var upkeep := room.get_energy_upkeep()
	var production_text := ""
	for res in production:
		production_text += "\nProduzione: %.1f %s / ciclo" % [production[res], res]
	# Infestata, allagata o squarciata: la stanza è ferma
	if not production.is_empty() and (room.infested or room.flooded or room.breached or StaffRules.is_idle(room)):
		production_text = "\nProduzione: ferma"
	var consumption := resource_manager.get_room_consumption(_selected_room_id)
	for res in consumption:
		production_text += " — Consumo: %.1f %s / ciclo" % [consumption[res], res]
	if upkeep > 0.0:
		production_text += "\nConsumo di Energia: %.1f ⚡ / ciclo%s" % [upkeep,
			" — SENZA ENERGIA, al buio" if _selected_room_id in resource_manager.unpaid_rooms else ""]

	var power_text := ""
	if room.type == RoomData.RoomType.GENERATORE:
		power_text = "Fornisce %.0f kW" % power_manager.get_generator_capacity(room)
		if MagneticManager.is_active():
			var pairs := MagneticManager.generator_pairs(room.id)
			power_text += " | Polo %s: %s N–S, %d con lo stesso polo (×%.2f)" % [MagneticManager.POLE_NAMES[room.polarity],
				"1 coppia" if pairs["opposite"] == 1 else "%d coppie" % pairs["opposite"],
				pairs["same"], MagneticManager.generator_multiplier(room.id)]
			if room.polarity_cooldown > 0:
				power_text += " — in riallineamento"
		if XenoManager.is_active():
			power_text += " | Mangia %d Biomassa per ciclo%s" % [XenoManager.FEED_PER_LEVEL * room.level,
				"" if room.fed else " — A DIGIUNO"]
	elif room.type == RoomData.RoomType.SERRA:
		var stopped := " (FERMA: senza energia)" if not room.powered else (" (FERMA: infestata)" if room.infested else "")
		power_text = "Carico %.0f kW | Produce %d Biomassa per ciclo%s" % [room.get_load_kw(),
			XenoManager.GREENHOUSE_PER_LEVEL * room.level, stopped]
	elif room.type == RoomData.RoomType.DEPOSITO_SCORIE:
		power_text = "Carico %.0f kW | Smaltisce %d Scorie per ciclo%s" % [room.get_load_kw(),
			NuclearManager.DISPOSAL_PER_LEVEL * room.level, "" if room.powered else " (FERMO: senza energia)"]
	elif room.type == RoomData.RoomType.ACCUMULATORE:
		power_text = "Carica %.0f / %.0f kW·ciclo | Eroga fino a %.0f kW" % [
			room.battery_charge, power_manager.get_battery_storage(room), power_manager.get_battery_rate(room)]
		var given: float = _last_grid_report.get("given", {}).get(room.id, 0.0)
		if given > 0.0:
			var left := int(room.battery_charge / given * ResourceManager.BASE_PRODUCTION_INTERVAL)
			power_text += "\n🔋 Sta dando %s kW: ancora %d min e %02d s" % [PowerArt.kw(given), left / 60, left % 60]
	else:
		power_text = "Carico %.0f kW" % room.get_load_kw()
		if MagneticManager.is_interfered(room.id):
			power_text += "\n〰 Interferenza magnetica (Generatore collegato): Laboratorio −30%, Infermeria cura meno"

	if _ROOM_EFFECTS.has(room.type):
		power_text += "\n" + _ROOM_EFFECTS[room.type]
	if room.type == RoomData.RoomType.OFFICINA and FinalProject.phase() == 1 and FinalProject.site() != null:
		power_text += "\n☄ " + ProjectText.workshop(resource_manager, _last_grid_report)["text"]
	if LaunchBays.is_hangar(room) and LaunchBays.required:
		power_text += "\n" + LaunchBays.describe(room)
	# Personale minimo e massimo (o posti, nelle stanze di cura)
	if room.type == RoomData.RoomType.GUARDIOLA:
		power_text += "\n" + PatrolManager.describe(room)
	if room.type == RoomData.RoomType.MENSA:
		power_text += "\n" + Canteen.describe()
	if room.type == RoomData.RoomType.SALA_TRASMISSIONI:
		power_text += "\n" + LiveShow.describe()
	if StaffRules.describe(room) != "":
		power_text += "\n" + StaffRules.describe(room)
	if not StaffRules.is_staffed(room):
		power_text += "\n🚷 SENZA PERSONALE: la stanza è ferma. Assegna almeno un %s." % \
			StaffRules.ROLE_NAMES[StaffRules.worker_role(room.type)]
	elif StaffRules.is_idle(room):
		power_text += "\n🌙 A quest'ora non c'è nessuno di turno: la stanza è ferma. Un addetto nell'altro turno la terrebbe aperta."
	elif Schedule.PLANTS.has(room.type) and StaffRules.is_staffed(room) and not StaffRules.is_manned(room):
		power_text += "\n🌙 A quest'ora non c'è nessuno di turno: va avanti da sé, ma rende il %d%% di quando è seguita." % roundi(
			100.0 * Schedule.PLANTS[room.type][1] / Schedule.PLANTS[room.type][0])
	# Vale per ogni tipo di stanza, Generatori e Serre compresi
	if room.flooded:
		power_text += "\n🌊 ALLAGATA: non lavora e chi c'è dentro si ammala. Manda un Manutentore o usa le pompe."
	if room.breached:
		power_text += "\n💨 SQUARCIATA: inagibile finché un Manutentore non la riporta sopra metà HP."
	elif BiomeManager.is_biome(GameData.BaseType.STAZIONE_SPAZIALE) and room.hp < room.max_hp * BiomeManager.SEAL_HP_RATIO:
		power_text += "\n⚠ Rischio decompressione: sotto %d HP chi è dentro muore. Evacuala o riparala." % int(room.max_hp * BiomeManager.BREACH_HP_RATIO)
	if room.infested:
		power_text += "\n🐛 INFESTATA: non lavora e chi c'è dentro si ammala. Assegna un Addetto Sicurezza o disinfesta."

	room_title.text = "%s — Livello %d/%d" % [type_name, room.level, room.max_level] if room.max_level > 1 else type_name
	var damage := ""
	if room.hp < room.max_hp:
		damage = "\n💥 ROVINATA%s. La ripara un Manutentore libero, piano; uno assegnato qui fa prima." % (
			" da: " + room.damage_text() if not room.damage_by.is_empty() else "")
	info_label.text = "HP %d/%d — Piano %d — ID %d%s\nEnergia: %s %s | Passaggi: %s\n%s%s%s" % [
		room.hp, room.max_hp, -room.position.y, _selected_room_id, damage,
		_power_status(_selected_room_id), _power_status_name(_selected_room_id),
		passage_text, power_text, production_text, "\nNella stanza:" if not here.is_empty() else "\nNella stanza: nessuno"
	]
	_update_power_buttons(room)
	_update_connect_button(room)
	project_box.visible = room.type == FinalProject.SITE_TYPE
	project_box.refresh(_last_grid_report)
	forge_box.visible = room.type == RoomData.RoomType.ARMERIA
	if forge_box.visible:
		forge_box.refresh()
	parts_box.visible = room.type == RoomData.RoomType.MAGAZZINO
	if parts_box.visible:
		parts_box.refresh()
	prison_box.visible = room.type == RoomData.RoomType.CELLA
	if prison_box.visible:
		prison_box.refresh()
	_place_room_box()
	_fit_room_box.call_deferred()

	upgrade_button.disabled = not room.can_upgrade()
	upgrade_button.text = "⬆ Potenzia (%d⚙️ %d💰 %d💾)" % [room.get_upgrade_metal_cost(), room.get_upgrade_funds_cost(), room.get_upgrade_research_cost()] \
		if room.can_upgrade() else "Livello massimo"
	# Un livello in più chiede altri kW: meglio saperlo prima
	var more: float = RoomData.LOAD_KW[room.type]
	var short := room.can_upgrade() and room.powered and more > 0.0 and power_manager.spare_for(room.id, more) < more - PowerNet.EPS
	upgrade_button.tooltip_text = "⚠ Chiederà %.0f kW in più, e qui non ne arrivano altri: servono una linea più grossa o più Generatori" % more if short \
		else "Un livello in più: +%.0f kW di carico" % more if more > 0.0 else ""


## Effetto delle stanze di cura e sociali sul personale, mostrato nella scheda
const _ROOM_EFFECTS := {
	RoomData.RoomType.ALLOGGI: "Effetto: −%d Stanchezza e +1 Salute per ogni ora di sonno" % WellbeingManager.REST_QUARTERS,
	RoomData.RoomType.INFERMERIA: "Effetto: +5 Salute all'ora con un Medico di turno, e la terapia dei traumi",
	RoomData.RoomType.BAR: "Ricreazione: −5 Stress all'ora · dopo 6 ore di fila −1 Salute all'ora",
	RoomData.RoomType.BIBLIOTECA: "Ricreazione: −3 Stress e −1 Stanchezza all'ora, senza controindicazioni",
	RoomData.RoomType.SALA_GIOCHI: "Ricreazione: −3 Stress all'ora, +1 Armonia con 2 o più persone · +1 Stanchezza, gli incompatibili litigano",
	RoomData.RoomType.GIARDINO_ZEN: "Ricreazione: −2 Stress e −2 Stanchezza all'ora, attenua i traumi · solo 2 persone per livello",
	RoomData.RoomType.OFFICINA: "Ripara il Robot, un elemento per volta: ogni Tecnico Hangar di turno ne prende uno e gli ridà circa il %d%% degli HP al minuto, 1⚙️ ogni %d HP. Fa più in fretta se è bravo in Meccanica, e solo un po' se la stanza è di livello alto. Con più Tecnici si riparano più elementi insieme. Prepara anche i carichi della navicella di supporto e, nell'Atto III, i blocchi per il Cantiere; se non ha altro da fare, i ricambi per il Magazzino" % [
		roundi(ResourceManager.REPAIR_PER_MINUTE), int(1.0 / ResourceManager.REPAIR_METAL_PER_HP)],
	RoomData.RoomType.MENSA: "Finito il turno ci vanno tutti, %d ore: −%d Stress e −%d Stanchezza all'ora. Chi mangia insieme fa amicizia, ma chi non si sopporta può litigare" % [
		Schedule.MEAL_HOURS, Canteen.RELIEF, Canteen.REST],
	RoomData.RoomType.MAGAZZINO: "I ricambi li prepara l'Officina, quando non ha altro da fare. I ladri vengono qui per primi",
	RoomData.RoomType.CELLA: "Tiene gli intrusi presi vivi: uno per livello. La serratura va a corrente",
	RoomData.RoomType.SALA_TRASMISSIONI: "Manda in TV lo scontro del Robot: si decide a ogni allarme, dal pannello del Robot. Più Ascolti, più Fondi. Ogni livello oltre il primo li aumenta del %d%%" % roundi(LiveShow.ROOM_BONUS * 100),
	RoomData.RoomType.ARMERIA: "I Tecnici Hangar costruiscono armi nuove per il Robot, una alla volta. Più Tecnici, o più livelli, e si fa prima",
	RoomData.RoomType.FONDERIA: "Trasforma l'Energia in Leghe",
	RoomData.RoomType.RADAR: "Rapporto d'intelligence (nel pannello del Robot), solo se acceso e alimentato\n" + EnemyManager.RADAR_HELP,
}

const _POWER_STATUS_NAMES := {
	"⚡": "alimentata", "🔋": "solo dagli Accumulatori: la linea verso i Generatori è interrotta", "⚫": "BLACKOUT",
	"⛔": "fusibile del ramo saltato", "⏻": "spenta", "❌": "non collegata"
}


func _power_status_name(id: int) -> String:
	var why: String = _last_grid_report.get("why", {}).get(id, "")
	if why == "interruttore":
		return "ramo spento dalla scatola"
	if _power_status(id) == "⚫" and why != "":
		return "BLACKOUT: la linea non regge" if why == "linea" else "BLACKOUT: mancano kW"
	return _POWER_STATUS_NAMES[_power_status(id)]


## Pulsanti del Pannello di controllo per la stanza selezionata.
func _update_power_buttons(room: RoomData) -> void:
	power_toggle_button.disabled = false
	power_toggle_button.text = "⏻ Spegni" if room.is_active else "⏻ Accendi"

	polarity_button.visible = MagneticManager.is_active() and room.type == RoomData.RoomType.GENERATORE
	polarity_button.text = "🧲 Inverti polo (%d⚙️)" % MagneticManager.FLIP_COST
	pest_control_button.visible = room.infested
	var no_demolition := base_manager.demolish_error(_selected_room_id)
	demolish_button.disabled = no_demolition != ""
	demolish_button.text = "🧨 Demolisci (−%d💰 +%d⚙️)" % [room.demolition_cost(), room.demolition_refund()]
	demolish_button.tooltip_text = no_demolition if no_demolition != "" else \
		"Toglie la stanza e libera lo spazio: rende il 30% delle Leghe spese, meno se è danneggiata. Le canaline restano"
	part_button.visible = SpareParts.is_broken(room) and SpareParts.room() != null
	part_button.disabled = SpareParts.fix_error(room) != ""
	part_button.text = "📦 Usa un ricambio (%d)" % SpareParts.stock()
	part_button.tooltip_text = SpareParts.fix_error(room) if part_button.disabled else \
		"La stanza%s torna a posto subito, anche con l'allarme che suona" % (", con la sua antenna," if LaunchBays.is_antenna(room) else ", col suo pozzo di lancio," if not room.shaft.is_empty() else "")
	pump_button.visible = room.flooded
	pump_button.text = "🌊 Pompe (%d💰)" % BiomeManager.PUMP_COST
	pest_control_button.text = "🐛 Disinfesta (%d💰)" % XenoManager.PEST_CONTROL_COST


# --- Pausa tattica e registro degli eventi ---

## Ferma o fa ripartire il tempo della base (cicli di produzione e riparazioni).
## In pausa si può ancora costruire, assegnare il personale e dare ordini.
## Durante un combattimento non si mette in pausa.
func set_time_paused(paused: bool) -> void:
	if paused and _combat_view != null:
		paused = false
		_refuse("Durante un combattimento la base non si mette in pausa")
	time_paused = paused
	resource_manager.set_process(not paused)
	damage_manager.set_process(not paused)
	raid_manager.set_process(not paused)
	patrol_manager.set_process(not paused)
	walk_manager.set_process(not paused)
	hud.show_paused(paused)


const MARKET_TAIL := " e mercato"
var _market_short := false       # non c'è posto: solo «Rete»
var _market_warns := false       # la rete ha un problema


func _name_market() -> void:
	power_toggle.text = "⚡ Rete%s%s" % ["" if _market_short else MARKET_TAIL, " ⚠" if _market_warns else ""]


## Coi caratteri grandi, e il pulsante della macchina in più, i pulsanti non ci stanno tutti: si rinuncia alla
## scritta «Zoom:», se non basta al pulsante «100%», e alla fine si accorcia «Rete e mercato».
func _fit_toolbar() -> void:
	var toolbar: Control = %Toolbar
	var label: Control = toolbar.get_node("ZoomLabel")
	var room := toolbar.get_parent_area_size().x + toolbar.offset_right - toolbar.offset_left
	var gap := toolbar.get_theme_constant("separation")
	var wide := -float(gap)
	for child: Control in toolbar.get_children():
		if child.visible or child in [label, %ZoomResetButton]:
			wide += child.get_combined_minimum_size().x + gap
	if power_toggle.visible and _market_short:
		wide += power_toggle.get_theme_font("font").get_string_size(MARKET_TAIL, HORIZONTAL_ALIGNMENT_LEFT, -1, power_toggle.get_theme_font_size("font_size")).x
	label.visible = wide <= room
	wide -= label.get_combined_minimum_size().x + gap
	%ZoomResetButton.visible = wide <= room
	wide -= %ZoomResetButton.get_combined_minimum_size().x + gap
	_market_short = wide > room
	_name_market()


## Pulsanti e mappa cominciano 8 pixel sotto la barra in alto, alta una o due righe.
func _fit_below_hud() -> void:
	var top: float = hud.position.y + maxf(hud.size.y, hud.get_combined_minimum_size().y) + 8.0
	var toolbar: Control = %Toolbar
	toolbar.offset_top = top
	toolbar.offset_bottom = top + toolbar.get_combined_minimum_size().y
	%MapArea.offset_top = toolbar.offset_bottom + 8.0


# --- Plancia: cassetti e riquadro della stanza ---

func _setup_board() -> void:
	var right_group := ButtonGroup.new()
	right_group.allow_unpress = true
	for pair in [[build_toggle, "build"], [robot_toggle, "robot"], [power_toggle, "power"]]:
		var button: Button = pair[0]
		var which: String = pair[1]
		button.button_group = right_group
		button.toggled.connect(func(on):
			if on:
				show_right_panel(which)
			elif right_panel == which and right_group.get_pressed_button() == null:
				# Spento a mano (non perché se n'è premuto un altro): il cassetto si chiude
				show_right_panel(""))
	staff_toggle.toggled.connect(show_staff_panel)
	%CloseRoomButton.pressed.connect(close_room_box)
	%AssignStaffButton.pressed.connect(func(): show_staff_panel(true))
	section_view.empty_clicked.connect(_on_empty_clicked)
	show_right_panel("")
	%RoomScroll.resized.connect(_on_map_resized)
	# All'inizio la base riempie la mappa; una partita caricata durante un attacco apre il Robot
	_fit_map.call_deferred()
	_update_alarm.call_deferred()


func _fit_map() -> void:
	if is_inside_tree():
		_map_size = %RoomScroll.size
		section_view.fit_to(_map_size)


## Lo spazio della mappa è cambiato (tutorial, elenco del personale, finestra): se la base
## era tutta in vista lo zoom si riadatta, altrimenti resta quello scelto dal giocatore.
func _on_map_resized() -> void:
	var was_fitted := is_equal_approx(section_view.zoom, section_view.fitted_zoom(_map_size))
	_map_size = %RoomScroll.size
	if was_fitted:
		_fit_map.call_deferred()


## Apre nel cassetto di destra Costruisci ("build"), Robot ("robot") o Rete ("power");
## "" lo chiude. Ne resta aperto uno alla volta.
func show_right_panel(which: String) -> void:
	right_panel = which
	right_drawer.visible = which != ""
	if _box_on_right:
		_place_room_box()        # i due riquadri non si coprono
	%BuildPanel.visible = which == "build"
	robot_panel.visible = which == "robot"
	%PowerPanel.visible = which == "power"
	build_toggle.set_pressed_no_signal(which == "build")
	robot_toggle.set_pressed_no_signal(which == "robot")
	power_toggle.set_pressed_no_signal(which == "power")
	if which != "":
		_fit_right_drawer.call_deferred()


## Il cassetto di destra è alto quanto il suo contenuto, al massimo quanto la mappa
## (oltre, scorre).
func _fit_right_drawer() -> void:
	if not is_inside_tree():
		return
	# Prima Godot ricalcola la disposizione del pannello appena mostrato
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var scroll: ScrollContainer = %RightScroll
	var content: float = scroll.get_child(0).get_combined_minimum_size().y
	scroll.custom_minimum_size.y = minf(content, maxf(120.0, %MapStage.size.y - 24.0))
	right_drawer.size.y = 0.0   # torna all'altezza minima del contenuto


## Apre o chiude l'elenco del personale (a sinistra).
func show_staff_panel(on: bool) -> void:
	staff_panel.visible = on
	staff_toggle.set_pressed_no_signal(on)
	_place_room_box()
	_make_room_for_staff()


## Con l'elenco del personale aperto la mappa si sposta alla sua destra, così nessuna
## stanza resta coperta (lo zoom si adatta in _on_map_resized).
func _make_room_for_staff() -> void:
	var scroll: ScrollContainer = %RoomScroll
	var inset: float = staff_panel.size.x + 8.0 if staff_panel.visible else 0.0
	if not is_equal_approx(scroll.offset_left, inset):
		scroll.offset_left = inset


## Clic su una casella vuota: annulla la scelta della stanza o chiude il riquadro.
func _on_empty_clicked() -> void:
	if _assigning != null:
		_cancel_assigning()
	else:
		power_board.close_box()
		close_room_box()


## Chiude il riquadro della stanza e la deseleziona.
func close_room_box() -> void:
	tube_button.set_pressed_no_signal(false)
	_selected_room_id = -1
	_refresh_ui(false)


const ROOM_BOX_WIDTH := 440.0

## Il riquadro del Cantiere sta a destra, quando a sinistra coprirebbe la macchina
var _box_on_right := false


## Il riquadro della stanza sta in basso a sinistra, accanto al Personale se è aperto.
func _place_room_box() -> void:
	var left: float = 8.0 + (staff_panel.size.x + 8.0 if staff_panel.visible else 0.0)
	if _box_on_right and not right_drawer.visible:
		left = maxf(left, %MapStage.size.x - ROOM_BOX_WIDTH - 20.0)
	room_box.offset_left = left
	room_box.offset_right = left + ROOM_BOX_WIDTH
	_place_status_box()


## Vero per il Cantiere, se il suo posto sullo schermo è quello dove si apre di solito il riquadro.
func _hides_the_machine(room: RoomData) -> bool:
	if room == null or room.type != FinalProject.SITE_TYPE or %MapStage.size.x < ROOM_BOX_WIDTH * 2.0 + 28.0:
		return false
	var spot: float = section_view.room_rect(room).get_center().x - %RoomScroll.scroll_horizontal + %RoomScroll.offset_left
	return spot < ROOM_BOX_WIDTH + 80.0


## Il messaggio sta in mezzo, in basso; se c'è il riquadro della stanza si sposta per non coprirlo.
func _place_status_box() -> void:
	var middle: float = %MapStage.size.x / 2.0
	var on_right: bool = room_box.visible and room_box.offset_left > middle - 8.0
	var free: float = room_box.offset_right + 8.0 if room_box.visible and not on_right else 8.0
	var most: float = room_box.offset_left - 8.0 - middle if on_right else middle - 8.0
	status_box.offset_left = maxf(minf(-320.0, most - 640.0), free - middle)
	status_box.offset_right = minf(status_box.offset_left + 640.0, most)


## Altezza della parte che scorre del riquadro: tutto il testo, ma senza coprire la mappa
## oltre metà altezza.
func _fit_room_box() -> void:
	var scroll: ScrollContainer = %InfoScroll
	var content: float = scroll.get_child(0).get_combined_minimum_size().y
	scroll.custom_minimum_size.y = minf(content, maxf(140.0, %MapStage.size.y * 0.55))


## Quanto manca al prossimo attacco, per prepararsi: « · attacco tra 4:35».
func _next_attack_text() -> String:
	if not WorldManager.is_active():
		return ""
	var seconds := int(GameState.attack_timer * ResourceManager.BASE_PRODUCTION_INTERVAL)
	return " · attacco tra %d:%02d" % [seconds / 60, seconds % 60]


## Attacco in corso: il pannello del Robot si apre da solo e il pulsante diventa rosso; finito
## l'attacco si richiude, se l'aveva aperto l'allarme. Quando si può partire per l'assalto finale si
## apre una volta, e il pulsante resta rosso: ma dice sempre fra quanto arriva il prossimo attacco.
func _update_alarm() -> void:
	var alarm := WorldManager.is_active() and WorldManager.is_alarm()
	var ready := StoryManager.can_launch_final()
	robot_toggle.text = "🚨 Robot — ATTACCO!" if alarm else "🤖 Robot" + _next_attack_text()
	robot_toggle.theme_type_variation = RobosawaTheme.PRIMARY_BUTTON if alarm or ready else &""
	if ((alarm and not _alarm_opened) or (ready and not _final_opened)) and _combat_view == null:
		_alarm_opened = alarm
		_final_opened = ready
		if link_bar.visible:
			_stop_building()
		elif section_view.electric:
			show_power_view(false)
		show_right_panel("robot")
	elif not alarm and _alarm_opened:
		_alarm_opened = false
		if right_panel == "robot":
			show_right_panel("")
	_final_opened = _final_opened and ready


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or _combat_view != null:
		return
	if _launching:
		get_viewport().set_input_as_handled()
		_launch_skipped.emit()
		return
	if event.keycode == KEY_P:
		set_time_paused(not time_paused)
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_E and not manual.visible:
		show_power_view(not section_view.electric)
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE:
		# Un passo alla volta: manuale, costruzione, riquadro della stanza, cassetti
		if manual.visible:
			_close_manual()
		elif schedule_panel.visible:
			_close_schedule()
		elif section_view.electric and section_view.drawing == "" and power_board.box_panel.visible:
			power_board.close_box()
		elif section_view.electric and section_view.drawing == "" and not room_box.visible:
			show_power_view(false)
		elif section_view.electric and section_view.is_building():
			power_board.use("")
		elif section_view.is_building():
			var had_bar := link_bar.visible
			_stop_building()
			_show_error("" if had_bar else "Costruzione annullata")
		elif _assigning != null:
			_cancel_assigning()
		elif room_box.visible:
			close_room_box()
		elif right_panel != "" or staff_panel.visible:
			show_right_panel("")
			show_staff_panel(false)
		else:
			return
		get_viewport().set_input_as_handled()


func _open_log() -> void:
	log_panel.refresh(_log_unread)
	log_panel.visible = true
	log_panel.move_to_front()
	_log_unread = 0
	hud.show_unread(0)


## Un evento della partita: va nella barra di stato e resta nel registro.
func _log_event(message: String) -> void:
	if message == "":
		return
	if GameState.log_event(message):
		_log_unread = mini(_log_unread + 1, GameState.event_log.size())
		hud.show_unread(_log_unread)
		_autosave_dirty = true
	_show_error(message)


## Un evento che danneggia la base: resta nel registro come gli altri, ma il messaggio è rosso e
## si ferma più a lungo.
func _log_alert(message: String) -> void:
	_log_event(message)
	status_box.theme_type_variation = RobosawaTheme.ALERT_PANEL


## Una cosa che non si può fare: il messaggio, col suono dell'errore.
func _refuse(message: String) -> void:
	Audio.play("errore")
	_show_error(message)


func _show_error(message: String) -> void:
	# Riquadro in basso sopra la mappa, visibile solo mentre c'è un messaggio
	error_label.text = message
	status_box.theme_type_variation = RobosawaTheme.STATUS_PANEL
	_place_status_box()
	status_box.visible = message != ""
	# Resta il tempo di leggerlo, a meno che nel frattempo ne arrivi un altro
	get_tree().create_timer(maxf(3.0, message.length() / 15.0)).timeout.connect(func():
		if error_label.text == message:
			error_label.text = ""
			status_box.visible = false
	)

# balance_sim.gd - Simulazione di partite intere per il bilanciamento (task.md §14.2)
# Uso (dalla cartella del progetto):
#   Godot --headless --path . -s tools/balance_sim.gd -- [opzioni]
# Opzioni (tutte facoltative):
#   energy=NUCLEARE,FOTONICA|all   Tesi da provare (default all)
#   base=GEOFRONT|all              Biomi (default GEOFRONT)
#   archetype=TITANO_SOLITARIO|all Archetipi (default all)
#   runs=3                         partite per combinazione
#   seed=1                         seme casuale della prima partita
#   tactics=smart|naive            tattiche del giocatore automatico
#   rival=auto|race|let            scelta col Black Robot
#   recluta=si                     dopo il duello recluta il Rivale invece di arrestarlo
#   out=res://../balance.csv       file CSV con una riga per partita
#   da=atto3                       parte dalle basi già fatte di tools/prove, all'inizio dell'Atto III
#   sala_giochi=si                 manda il personale libero in Sala Giochi per l'Armonia
#   rete=si                        costruisce attorno a una scala, con corridoi per le stanze lontane
#   trace=60                       stampa lo stato della partita ogni 60 cicli
#   fights=si                      una riga per ogni scontro: contro chi, com'è andata la Sortita e con che cosa si è vinto
#   raids=no                       niente incursioni nella base, per confronto
#   supporto=no                    niente navicella di supporto, per confronto
#   armeria=no                     niente Armeria, per confronto
#   mensa=no, magazzino=no         lo stesso per la Mensa e per il Magazzino
#   cella=no, diretta=no           lo stesso per la Cella di contenimento e per la Sala trasmissioni
#   cella=prudente                 ogni prigioniero si studia una volta sola, poi si consegna
#   boss=pilota                    contro il Boss le mosse le sceglie il Pilota (default: ordini del bot)
#   boss=attento|casuale           negli scontri che contano si gioca il duello a decisioni, difendendosi
#                                  bene o a caso; quelli rapidi li fa il Pilota automatico
# Gli script lanciati con -s vengono compilati prima degli autoload: la logica vera
# sta in sim_bot.gd, caricato dopo il primo frame.
extends SceneTree

var _bot


func _initialize() -> void:
	await process_frame
	var opts := _options()
	var energies := _pick(opts.get("energy", "all"), GameData.EnergyType)
	var bases := _pick(opts.get("base", "GEOFRONT"), GameData.BaseType)
	var archetypes := _pick(opts.get("archetype", "all"), GameData.RobotArchetype)
	var runs := int(opts.get("runs", "3"))
	var game_seed := int(opts.get("seed", "1"))
	var rows: Array = []
	var bot_script = load("res://tools/sim_bot.gd")
	if bot_script == null or not bot_script.can_instantiate():
		push_error("sim_bot.gd non compila")
		quit(1)
		return
	for energy in energies:
		for base in bases:
			for archetype in archetypes:
				for i in runs:
					seed(game_seed)
					game_seed += 1
					_bot = bot_script.new()
					_bot.tactics = opts.get("tactics", "smart")
					_bot.rival = opts.get("rival", "auto")
					_bot.recruit_rival = opts.get("recluta", "no") == "si"
					_bot.trace = int(opts.get("trace", "0"))
					_bot.trace_fights = opts.get("fights", "no") == "si"
					_bot.boss_moves = opts.get("boss", "ordini")
					_bot.sala_giochi = opts.get("sala_giochi", "no") == "si"
					_bot.with_raids = opts.get("raids", "si") == "si"
					_bot.with_support = opts.get("supporto", "si") == "si"
					_bot.with_armory = opts.get("armeria", "si") == "si"
					_bot.with_canteen = opts.get("mensa", "si") == "si"
					_bot.with_store = opts.get("magazzino", "si") == "si"
					_bot.with_cell = opts.get("cella", "si") != "no"
					_bot.keep_prisoner = opts.get("cella", "si") != "prudente"
					_bot.with_studio = opts.get("diretta", "si") == "si"
					_bot.network = opts.get("rete", "no") == "si"
					if opts.get("da", "") == "atto3":
						_bot.start_from = "res://tools/prove/atto3_%s.json" % String(GameData.EnergyType.keys()[energy]).to_lower()
					var row: Dictionary = await _bot.play(self, energy, base, archetype)
					row["seed"] = game_seed - 1
					rows.append(row)
					print(_line(row))
					if _bot.trace > 0:
						print("  diverbi: %s" % row["quarrels"])
	_summary(rows)
	_flow_summary(rows)
	_fight_summary(rows)
	var pf := { "ciclo": 0.0, "scontri": 0.0, "missioni_fallite": 0, "missioni": 0 }
	for r in rows:
		for k in pf:
			pf[k] += r["panic_flow"][k]
	print("\n== Panico totale (somma delle 8 regioni) per fonte, media a partita ==")
	var finals := 0
	var final_wins := 0
	for r in rows:
		for f in r["fight_log"]:
			if f["final"]:
				finals += 1
				final_wins += 1 if f["victory"] else 0
	print("assalti finali: %d tentati, %d riusciti" % [finals, final_wins])
	print("ciclo (calma, missioni, città non difese) %+.0f  |  scontri %+.0f  |  missioni ONU fallite %.1f su %.1f" % [
		pf["ciclo"] / rows.size(), pf["scontri"] / rows.size(), float(pf["missioni_fallite"]) / rows.size(), float(pf["missioni"]) / rows.size()])
	_mutiny_summary(rows)
	_final_summary(rows)
	_sortie_summary(rows)
	_mission_summary(rows)
	_raid_summary(rows)
	_show_summary(rows)
	_life_summary(rows)
	_project_summary(rows)
	if opts.has("out"):
		_write_csv(ProjectSettings.globalize_path(opts["out"]) if opts["out"].begins_with("res://") else opts["out"], rows)
	quit()


## Le incursioni: quante, quante fermate in tempo, che danni hanno fatto, quanto durano.
func _raid_summary(rows: Array) -> void:
	print("\n== incursioni ==")
	for r in rows:
		var list: Array = r["raids"]
		var stopped := list.filter(func(x): return not x["done"]).size()
		print("%d incursioni, %d fermate prima, %d sabotaggi, rubati %d, eliminati %d, fuggiti %d, guardie ritirate %d, durata %s s, difese %s" % [
			list.size(), stopped, list.filter(func(x): return x["done"] and x["goal"] == "sabotaggio").size(),
			list.reduce(func(a, x): return a + x["stolen"], 0), list.reduce(func(a, x): return a + x["killed"], 0),
			list.reduce(func(a, x): return a + x["escaped"], 0), r["guards_down"],
			list.map(func(x): return roundi(x["seconds"])), r["defences"]])


## Le dirette TV e i prigionieri.
func _show_summary(rows: Array) -> void:
	print("\n== dirette e prigionieri ==")
	for r in rows:
		var list: Array = r["shows"]
		var seen := list.filter(func(x): return x["vinta"] and not x["saltata"])
		print("dirette: sala %s, %d in tutto, %d vinte, %d saltate, Ascolti medi %.0f%% (da %s a %s), Fondi %d" % ["sì" if r["studio"] else "no", list.size(), seen.size(),
			list.filter(func(x): return x["saltata"]).size(), seen.reduce(func(a, x): return a + x["ascolti"], 0.0) / maxi(seen.size(), 1),
			seen.map(func(x): return x["ascolti"]).min() if not seen.is_empty() else "-", seen.map(func(x): return x["ascolti"]).max() if not seen.is_empty() else "-",
			list.reduce(func(a, x): return a + x["fondi"], 0)])
		print("prigionieri: %s, squadre venute a liberarli %d, famiglie studiate %s" % [r["prisoners"],
			r["raids"].filter(func(x): return x["goal"] == "liberazione").size(), r["studied"]])


## Come sta la gente in ogni atto: stanchezza, stress, abilità, ore coperte delle stanze.
func _life_summary(rows: Array) -> void:
	print("\n== la vita nella base, media per atto ==")
	for r in rows:
		for act: int in r["life"]:
			var sums: Dictionary = r["life"][act]
			var parts := []
			for key: String in sums:
				if key != "cicli":
					parts.append("%s %.1f" % [key, sums[key] / sums["cicli"]])
			print("atto %d  %s" % [act, "  ".join(parts)])


## L'Atto III: quanti minuti dopo il suo inizio finisce ogni fase del Progetto Finale, e com'è andata.
func _project_summary(rows: Array) -> void:
	print("\n== Atto III ==")
	for r in rows:
		var log: Dictionary = r["project"]
		var minute: float = r["minutes"] / r["cycles"]      # un ciclo in minuti
		if not log.has("inizio"):
			continue
		var parts := []
		for key: String in log:
			if key != "inizio":
				parts.append("%s %.1f" % [key, (log[key] - log["inizio"]) * minute])
		var generals: Array = r["fight_log"].filter(func(f): return f["general"])
		var finals: Array = r["fight_log"].filter(func(f): return f["final"])
		print("progetto: %s, fine %.1f min | generale %d/%d | assalti %d/%d | varco a %d | carica ferma %d cicli | atto I %.1f II %.1f III %.1f" % [
			", ".join(parts), (r["cycles"] - log["inizio"]) * minute,
			generals.filter(func(f): return f["victory"]).size(), generals.size(), finals.filter(func(f): return f["victory"]).size(), finals.size(),
			r["countdown"], r["charge_stops"], r["minutes_by_act"].get(1, 0.0), r["minutes_by_act"].get(2, 0.0), r["minutes_by_act"].get(3, 0.0)])
		var raids: Array = r["raids"].filter(func(x): return x["goal"] in ["macchina", "nucleo"])
		print("   alieni alla macchina: %s | rivale %s, rischio %d%%, città affidate %d" % [
			", ".join(raids.map(func(x): return "%s %s (uccisi %d, fuggiti %d, guardie %d, %d s)" % ["ASSEDIO" if x["siege"] else x["goal"],
				"PASSATI" if x["done"] else "fermati", x["killed"], x["escaped"], x["guards"], x["seconds"]])), r["rival"], r["risk"], r["ally_cities"]])
		var beasts := {}
		for f in r["fight_log"]:
			beasts[f["beast"]] = beasts.get(f["beast"], 0) + 1
		print("   mostri: %d diversi in %d scontri %s" % [beasts.size(), r["fight_log"].size(), beasts])
		var apt: Array = r["fight_log"].filter(func(f): return f["forged_for"])
		var armed: Array = apt.filter(func(f): return f["right_arm"])
		print("   armeria: %s | l'arma adatta a bordo in %d scontri su %d, vinti %d; senza, vinti %d" % [", ".join(r["forged"]) if not r["forged"].is_empty() else "niente",
			armed.size(), apt.size(), armed.filter(func(f): return f["victory"]).size(), apt.filter(func(f): return f["victory"] and not f["right_arm"]).size()])
		var whole: Array = r["launch_hp"]
		print("   spazio: %d stanze, %d per il limite, %d caselle libere %s" % [r["space"]["rooms"], r["space"]["counted"], r["space"]["free"], r["space"]["kinds"]])
		print("   officina: Robot alla partenza in media %d%%, sotto l'80%% %d volte su %d (la peggiore %d%%) | ricambi %s | mensa dal ciclo %d, pasti in camera %d" % [
			100.0 * whole.reduce(func(sum, x): return sum + x, 0.0) / maxi(whole.size(), 1), whole.filter(func(x): return x < 0.8).size(), whole.size(),
			100.0 * (whole.min() if not whole.is_empty() else 1.0), r["spares"], r["canteen"][0], r["canteen"][1]])


func _options() -> Dictionary:
	var result := {}
	for arg in OS.get_cmdline_user_args():
		var parts := arg.split("=", true, 1)
		if parts.size() == 2:
			result[parts[0]] = parts[1]
	return result


func _pick(value: String, enum_dict: Dictionary) -> Array:
	if value == "all":
		return enum_dict.values()
	return Array(value.split(",")).map(func(k): return enum_dict[k.strip_edges().to_upper()])


func _line(r: Dictionary) -> String:
	return "%-12s %-18s %-18s %-10s %-12s %5.0f min  atto %d  I %d/%d  II %d/%d  III %d/%d  duelli %d/%d  liv %d  robot %s  persi %d" % [
		r["energy"], r["base"], r["archetype"], r["outcome"], r["ending"] if r["ending"] != "" else r["reason"],
		r["minutes"], r["act"], r["act1"]["wins"], r["act1"]["fights"], r["act2"]["wins"], r["act2"]["fights"],
		r["act3"]["wins"], r["act3"]["fights"], r["duel_wins"], r["duels"], r["level"], r["robot"], r["lost"]]


## Riepilogo per Tesi e per Archetipo: finali raggiunti, durata e vittorie per atto.
func _summary(rows: Array) -> void:
	for key in ["energy", "archetype", "base"]:
		print("\n== per %s ==" % key)
		var groups := {}
		for r in rows:
			groups.get_or_add(r[key], []).append(r)
		for g in groups:
			var list: Array = groups[g]
			var won := list.filter(func(r): return r["outcome"] == "Vittoria!").size()
			var rates := []
			for act in ["act1", "act2", "act3"]:
				var f := 0
				var w := 0
				for r in list:
					f += r[act]["fights"]
					w += r[act]["wins"]
				rates.append("%3.0f%%" % (100.0 * w / f) if f > 0 else "  - ")
			var minutes := list.map(func(r): return r["minutes"])
			var avg: float = minutes.reduce(func(a, b): return a + b, 0.0) / list.size()
			var reasons := {}
			for r in list:
				var k: String = r["ending"] if r["outcome"] == "Vittoria!" else (r["reason"] if r["reason"] != "" else r["outcome"])
				reasons[k] = reasons.get(k, 0) + 1
			print("%-20s finali %d/%d  durata %4.0f min  vittorie atto I %s  II %s  III %s  %s" % [
				g, won, list.size(), avg, rates[0], rates[1], rates[2], reasons])


## Flussi medi di risorse per minuto, per atto: saldo del ciclo di produzione, degli
## scontri e delle spese del giocatore.
func _flow_summary(rows: Array) -> void:
	print("\n== flussi medi per minuto (ciclo / scontri / spese) ==")
	for act in [1, 2, 3]:
		var minutes := 0.0
		var totals := {}
		for r in rows:
			minutes += r["minutes_by_act"].get(act, 0.0)
			for kind in r["flows"].get(act, {}):
				for res in r["flows"][act][kind]:
					var key: String = res + "/" + kind
					totals[key] = totals.get(key, 0.0) + r["flows"][act][kind][res]
		if minutes == 0.0:
			continue
		var parts := []
		for res in ["energia", "leghe", "fondi", "dati"]:
			parts.append("%s %+.0f / %+.0f / %+.0f" % [res, totals.get(res + "/ciclo", 0.0) / minutes,
				totals.get(res + "/scontri", 0.0) / minutes, totals.get(res + "/spese", 0.0) / minutes])
		print("Atto %d (%.0f min in tutto): %s" % [act, minutes, "  |  ".join(parts)])
	print("== spese volute e fermate da ogni risorsa (in equilibrio se si assomigliano) ==")
	for act in [1, 2, 3]:
		var sum := { "leghe": 0, "fondi": 0, "dati": 0 }
		for r in rows:
			for res in r["lacking"].get(act, {}):
				sum[res] += r["lacking"][act][res]
		print("Atto %d: %s" % [act, sum])


## Scontri normali a gruppi di 10 vittorie: livello nemico, potenza del Robot
## (Attacco + Difesa + Velocità), percentuale di vittorie e HP rimasti al Robot.
func _fight_summary(rows: Array) -> void:
	print("\n== scontri normali per fascia di avanzamento ==")
	var bands := {}
	for r in rows:
		var n := 0
		for f in r["fight_log"]:
			if f["final"] or f["duel"]:
				continue
			var band: int = n / 10
			n += 1
			var b: Dictionary = bands.get_or_add(band, { "fights": 0, "wins": 0, "level": 0.0, "power": 0.0, "hp": 0.0 })
			b["fights"] += 1
			b["wins"] += 1 if f["victory"] else 0
			b["level"] += f["level"]
			b["power"] += f["power"]
			b["hp"] += f["hp_left"] if f["victory"] else 0.0
	var keys := bands.keys()
	keys.sort()
	for k in keys:
		var b: Dictionary = bands[k]
		print("scontri %3d-%3d: %4d scontri  liv %4.1f  potenza Robot %5.1f  vittorie %3.0f%%  HP rimasti %3.0f%%" % [
			k * 10 + 1, k * 10 + 10, b["fights"], b["level"] / b["fights"], b["power"] / b["fights"],
			100.0 * b["wins"] / b["fights"], 100.0 * b["hp"] / maxi(b["wins"], 1)])


func _write_csv(path: String, rows: Array) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Non posso scrivere %s" % path)
		return
	file.store_line("energy,base,archetype,seed,outcome,ending,reason,minutes,act,act1_w,act1_f,act2_w,act2_f,act3_w,act3_f,duel_w,duels,final_win,level,robot,rooms,staff,lost,techs,sanita,panic,energia,leghe,fondi,dati")
	for r in rows:
		var res: Dictionary = r["resources"]
		file.store_line(",".join([r["energy"], r["base"], r["archetype"], r["seed"], r["outcome"], r["ending"], r["reason"],
			"%.0f" % r["minutes"], r["act"], r["act1"]["wins"], r["act1"]["fights"], r["act2"]["wins"], r["act2"]["fights"],
			r["act3"]["wins"], r["act3"]["fights"], r["duel_wins"], r["duels"], r["final_win"], r["level"], r["robot"],
			r["rooms"], r["staff"], r["lost"], r["techs"], r["sanita"], "%.0f" % r["panic"],
			res["energia"], res["leghe"], res["fondi"], res["dati"]].map(func(v): return str(v))))
	print("\nCSV: %s" % path)


## Da dove se ne va la Sanità: partite finite in ammutinamento contro le altre.
func _mutiny_summary(rows: Array) -> void:
	print("\n== Sanità per causa e Armonia, media a partita ==")
	for group in ["ammutinamento", "altre"]:
		var list := rows.filter(func(r): return (r["reason"] == "ammutinamento") == (group == "ammutinamento"))
		if list.is_empty():
			continue
		var flow := {}
		var harmony := {}
		var quarrels := {}
		var events := {}
		var crash := {}
		var crash_minutes := 0.0
		var cycles := 0
		for r in list:
			cycles += r["cycles"]
			crash_minutes += r["crash_minutes"]
			for k in r["crash_flow"]:
				crash[k] = crash.get(k, 0) + r["crash_flow"][k]
			for k in r["sanity_flow"]:
				flow[k] = flow.get(k, 0) + r["sanity_flow"][k]
			for k in r["harmony_cycles"]:
				harmony[k] = harmony.get(k, 0) + r["harmony_cycles"][k]
			for k in r["quarrels"]:
				quarrels[k] = quarrels.get(k, 0) + r["quarrels"][k]
			for k in r.get("staff_events", {}):
				events[k] = events.get(k, 0) + r["staff_events"][k]
		var n := float(list.size())
		var parts := []
		for k in flow:
			parts.append("%s %+.0f" % [k, flow[k] / n])
		print("%-14s %2d partite  Sanità: %s" % [group, list.size(), "  ".join(parts)])
		parts = []
		for k in crash:
			parts.append("%s %+.0f" % [k, crash[k] / n])
		print("               a fine partita: stipendi %.1f per ciclo (di cui aumenti %.1f), finanziamento %.1f, regioni ritirate %.1f" % [
			list.reduce(func(a, r): return a + r["payroll"], 0) / n, list.reduce(func(a, r): return a + r["raises"], 0) / n,
			list.reduce(func(a, r): return a + r["funding"], 0) / n, list.reduce(func(a, r): return a + r["withdrawn"], 0) / n])
		print("               dall'ultima Sanità 100 (%.0f min prima della fine): %s" % [crash_minutes / n, "  ".join(parts)])
		print("               Armonia <25 per il %.0f%% dei cicli, <40 per il %.0f%%  |  coppie incompatibili insieme %.2f per ciclo" % [
			100.0 * harmony["sotto_25"] / cycles, 100.0 * harmony["sotto_40"] / cycles, float(harmony["coppie_incompatibili"]) / cycles])
		parts = []
		for k in quarrels:
			parts.append("%s %.1f" % [k, quarrels[k] / n])
		print("               diverbi: %s" % "  ".join(parts))
		parts = []
		for k in events:
			parts.append("%s %.1f" % [k, events[k] / n])
		print("               eventi del personale: %s" % "  ".join(parts))


## Missioni ONU per tipo: compiute / fallite, in totale.
func _mission_summary(rows: Array) -> void:
	var total := {}
	for r in rows:
		for k in r["missions"]:
			total[k] = total.get(k, 0) + r["missions"][k]
	var parts := []
	var types := []
	for k in total:
		var t: String = k.trim_prefix("mission_").trim_suffix("_ok").trim_suffix("_ko")
		if t not in types:
			types.append(t)
	for t in types:
		var ok: int = total.get("mission_%s_ok" % t, 0)
		var ko: int = total.get("mission_%s_ko" % t, 0)
		parts.append("%s %d/%d" % [t, ok, ok + ko])
	print("\n== Missioni ONU compiute / assegnate ==\n%s" % "  ".join(parts))
	for group in ["Taglio Fondi", "vinte", "altre"]:
		var list := rows.filter(func(r): return _group(r) == group)
		if list.is_empty():
			continue
		var log := {}
		for r in list:
			for k in r["panic_log"]:
				log[k] = log.get(k, 0) + r["panic_log"][k]
		parts = []
		for k in log:
			parts.append("%s %+.0f" % [k, log[k] / float(list.size())])
		print("Panico totale per causa, %s (%d): %s" % [group, list.size(), "  ".join(parts)])
		var refusals := {}
		for r in list:
			for k in r["launch_refusals"]:
				refusals[k] = refusals.get(k, 0) + r["launch_refusals"][k]
		parts = []
		for k in refusals:
			parts.append("%s ×%.1f" % [k, refusals[k] / float(list.size())])
		print("    lanci rifiutati (cicli): %s" % "  ".join(parts))
	for r in rows:
		var p: Dictionary = r["plant"]
		var all: float = maxf(p["stanze"], 1) / 100.0
		var bays: Dictionary = r["launches"]
		print("    pozzi di lancio: %s" % "  ".join(bays.keys().map(func(k): return "%s %d" % [k, bays[k]])))
		print("    impianto: %d linee posate, %d tratti (%d dorsali), %d scatole, %d canaline bruciate; stanze al buio: staccate %.1f%%, linea piena %.1f%%, mancano kW %.1f%%" % [
			p["linee"], p["tratti"], p["dorsali"], p["scatole"], p["bruciate"], p["staccata"] / all, p["linea"] / all, p["kw"] / all])


func _group(r: Dictionary) -> String:
	if r["outcome"] == "Vittoria!":
		return "vinte"
	return "Taglio Fondi" if r["reason"] == "fondi" else "altre"


## Assalti finali uno per uno: cosa li rende duri.
func _final_summary(rows: Array) -> void:
	print("\n== Assalti finali ==")
	for r in rows:
		for f in r["fight_log"]:
			if not f["final"]:
				continue
			var i: Dictionary = f["info"]
			print("%-12s %-18s seed %d  %s  liv %d  fasi %d  potenza %d  %s%s%s%s  HP Robot %.0f%%  Boss %.0f%%  adattamenti %s" % [
				r["energy"], r["archetype"], r["seed"], "VINTO" if f["victory"] else "perso", i.get("level", 0), i.get("stage", 0),
				f["power"], "NEMESI " + i.get("ability", "") + " " if i.get("nemesis", false) else "",
				"FREDDO " if i.get("cold", false) else "", "VERDE " if i.get("green", false) else "",
				"TRADITO " if i.get("betrayed", false) else "", 100 * f["hp_left"], 100 * f["boss_left"], i.get("adaptations", [])])
			print("      nemici %d (HP %d, attacco %d)  navicelle %s" % [i.get("enemies", 0), i.get("enemy_hp", 0), i.get("enemy_atk", 0), i.get("ships", [])])


## Durata della Sortita in tempo reale, per atto.
func _sortie_summary(rows: Array) -> void:
	var parts := []
	for act in [1, 2, 3]:
		var times := []
		for r in rows:
			for f in r["fight_log"]:
				if f["act"] == act and f.has("sortie_s"):
					times.append(f["sortie_s"])
		if times.is_empty():
			continue
		times.sort()
		parts.append("atto %d mediana %.0f s (max %.0f)" % [act, times[times.size() / 2], times[-1]])
	print("\n== Durata della Sortita ==\n%s" % "  |  ".join(parts))

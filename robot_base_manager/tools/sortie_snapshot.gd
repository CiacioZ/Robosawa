# sortie_snapshot.gd - Fotografia della Sortita in una partita vera (per controllare il disegno)
# Uso: Godot --path . -s tools/sortie_snapshot.gd -- out=/percorso/sortita.png [secondi=6]
# Serve la finestra (niente --headless). Come balance_sim.gd, la logica sta in uno
# script caricato dopo il primo frame, quando gli autoload esistono.
extends SceneTree


func _initialize() -> void:
	await process_frame
	var body: Node = load("res://tools/sortie_snapshot_body.gd").new()
	root.add_child(body)

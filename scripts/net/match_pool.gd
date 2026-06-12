class_name NetMatchPool
extends Node
## Hosts many simultaneous server-side duels in one process. Each match lives
## inside a SubViewport with `own_world_3d = true`, i.e. its own World3D and
## physics space — fighters in one duel can never collide with, raycast into,
## or hear another duel, even though every map sits at the origin.
##
## NOT WIRED IN YET: net.gd still runs a single match via `_active_match`.
## Integration steps: docs/superpowers/plans/2026-06-12-concurrent-matches.md.

## Soft cap. A duel is 2 character bodies + static map geometry; a small box
## handles far more, but the lobby should refuse joins past this rather than
## degrade every running match.
const MAX_MATCHES := 16

var _hosts := {}  # NetMatchServer -> SubViewport

func count() -> int:
	return _hosts.size()

func has_capacity() -> bool:
	return _hosts.size() < MAX_MATCHES

## A rendering-disabled viewport whose only job is owning a physics world.
static func make_isolated_world() -> SubViewport:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.size = Vector2i(2, 2)  # minimum; nothing is ever drawn
	return vp

## Spins up one isolated duel. Same signature contract as NetMatchServer.setup
## so net.gd's rpc_join_challenge can switch over with a two-line change.
func start_match(peer_ids: Array, map_id: int, names: Array,
		onchain_match := {}) -> NetMatchServer:
	if not has_capacity():
		return null
	var vp := make_isolated_world()
	var m := NetMatchServer.new()
	m.setup(peer_ids, map_id, names, onchain_match)
	vp.add_child(m)
	add_child(vp)
	_hosts[m] = vp
	# NetMatchServer frees itself ~1 s after the result; reap its world then.
	m.tree_exited.connect(_on_match_gone.bind(m))
	return m

func _on_match_gone(m: NetMatchServer) -> void:
	var vp: SubViewport = _hosts.get(m)
	_hosts.erase(m)
	if is_instance_valid(vp):
		vp.queue_free()

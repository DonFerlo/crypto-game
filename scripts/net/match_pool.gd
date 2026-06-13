class_name NetMatchPool
extends Node
## Hosts many simultaneous server-side duels in one process. Each match lives
## inside a SubViewport with `own_world_3d = true`, i.e. its own World3D and
## physics space — fighters in one duel can never collide with, raycast into,
## or hear another duel, even though every map sits at the origin.
##
## NOT WIRED IN YET: net.gd still runs a single match via `_active_match`.
## Integration steps: docs/superpowers/plans/2026-06-12-concurrent-matches.md.

## Weighted soft cap (spec §8): a duel costs 1, a Mini Royale costs 4 (8
## bodies + the big map). The lobby refuses joins past this rather than
## degrade every running match.
const MAX_WEIGHT := 16
const WEIGHT_DUEL := 1
const WEIGHT_BR := 4

var _hosts := {}  # match node -> SubViewport
var _weights := {}  # match node -> int

func count() -> int:
	return _hosts.size()

func used_weight() -> int:
	var w := 0
	for k in _weights:
		w += int(_weights[k])
	return w

func has_capacity(weight := WEIGHT_DUEL) -> bool:
	return used_weight() + weight <= MAX_WEIGHT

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
	_weights[m] = WEIGHT_DUEL
	# NetMatchServer frees itself ~1 s after the result; reap its world then.
	m.tree_exited.connect(_on_match_gone.bind(m))
	return m

## Spins up one isolated royale (peers + server bots).
func start_br_match(peer_ids: Array, names: Array, loot_seed: int,
		wallets: Array = [], onchain: Dictionary = {}) -> NetBrServer:
	if not has_capacity(WEIGHT_BR):
		return null
	var vp := make_isolated_world()
	var m := NetBrServer.new()
	m.setup(peer_ids, names, loot_seed, wallets, onchain)
	vp.add_child(m)
	add_child(vp)
	_hosts[m] = vp
	_weights[m] = WEIGHT_BR
	m.tree_exited.connect(_on_match_gone.bind(m))
	return m

func _on_match_gone(m: Node) -> void:
	var vp: SubViewport = _hosts.get(m)
	_hosts.erase(m)
	_weights.erase(m)
	if is_instance_valid(vp):
		vp.queue_free()

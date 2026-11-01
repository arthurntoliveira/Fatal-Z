class_name Rewards
extends RefCounted
## Rank and Fragments for a finished run. All the numbers are here.
##
## Rank (S..D) from the rhythm (on-beat share of judged actions), shot
## accuracy and time on high Frenzy tiers. A failed run is capped at C.
## Fragments: the stage reward for completing it (a share of it for how far a
## failed run got), plus bonuses for score, rhythm and accuracy, all scaled by
## the difficulty. Computed once per run (Game.finish_run()).

const RANKS := [["S", 0.82], ["A", 0.68], ["B", 0.52], ["C", 0.36]]
## Share of the stage reward a failed run gets, at full progress.
const FAIL_SHARE := 0.4
const SCORE_PER_FRAGMENT := 600.0
const RHYTHM_BONUS := 60.0
const ACCURACY_BONUS := 40.0
const FIRST_CLEAR_BONUS := 100


static func rhythm(stats: Dictionary) -> float:
	var judged: int = stats.perfect + stats.good + stats.miss
	return (stats.perfect + stats.good * 0.6) / float(judged) if judged > 0 else 0.0


static func accuracy(stats: Dictionary) -> float:
	return float(stats.shots_hit) / float(stats.shots_fired) if stats.shots_fired > 0 else 0.0


static func rank(stats: Dictionary, completed: bool) -> String:
	var high := float(stats.high_frenzy_time) / maxf(float(stats.time), 1.0)
	var score := 0.5 * rhythm(stats) + 0.25 * accuracy(stats) + 0.25 * minf(high * 1.5, 1.0)
	var out := "D"
	for r in RANKS:
		if score >= r[1]:
			out = r[0]
			break
	if not completed and out in ["S", "A", "B"]:
		out = "C"
	return out


static func fragments(stats: Dictionary, stage: StageData, difficulty: int, completed: bool, first_clear: bool) -> int:
	var base := float(stage.reward_base) * (1.0 if completed else FAIL_SHARE * float(stats.progress))
	var bonus := float(stats.points) / SCORE_PER_FRAGMENT + RHYTHM_BONUS * rhythm(stats) + ACCURACY_BONUS * accuracy(stats)
	if not completed:
		bonus *= 0.5
	var total := (base + bonus) * Difficulty.value(difficulty, "reward")
	if completed and first_clear:
		total += FIRST_CLEAR_BONUS
	return maxi(roundi(total), 0)

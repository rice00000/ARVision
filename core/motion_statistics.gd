class_name MotionStatistics
## What the game's results and the motion lab both count with.

const Z := 1.959964   # 95 %


## The median of [param values] with its n; median_s is null when there are none.
static func median_seconds(values: Array) -> Dictionary:
	var sorted := values.duplicate()
	sorted.sort()
	var n := sorted.size()
	if n == 0:
		return {median_s = null, n = 0}
	var median: float = sorted[n / 2] if n % 2 == 1 else (sorted[n / 2 - 1] + sorted[n / 2]) / 2.0
	return {median_s = snappedf(median, 0.001), n = n}


## 95 % Wilson score interval for k successes out of n (sensible at small n and at 0/n or n/n): [lo, hi] as
## proportions; [] when n = 0.
static func wilson(k: int, n: int) -> Array:
	if n <= 0:
		return []
	var p := float(k) / n
	var z2 := Z * Z
	var denom := 1.0 + z2 / n
	var centre := (p + z2 / (2.0 * n)) / denom
	var half := Z * sqrt(p * (1.0 - p) / n + z2 / (4.0 * n * n)) / denom
	return [maxf(0.0, centre - half), minf(1.0, centre + half)]

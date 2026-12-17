#!/usr/bin/env bash
# Runs every test/unit/*_verify.tscn headless with a per-test timeout and fails
# the build if any test fails or hangs.
#
# Usage:
#   GODOT=/path/to/godot ./scripts/ci/run_test_suite.sh
#
# Env overrides:
#   GODOT          path to the Godot binary (default: "godot" on PATH)
#   TEST_TIMEOUT   per-test timeout in seconds (default: 60)
#   PROJECT_PATH   path to the project root (default: ".")
#   FAILED_LOG_DIR where per-test logs are kept (default: /tmp/godot_test_logs)
set -u

GODOT="${GODOT:-godot}"
TEST_TIMEOUT="${TEST_TIMEOUT:-60}"
PROJECT_PATH="${PROJECT_PATH:-.}"
FAILED_LOG_DIR="${FAILED_LOG_DIR:-/tmp/godot_test_logs}"

SELECTED=0
PASS=0
FAIL=0
HANG=0
SKIP=0
ISSUES=()

mkdir -p "$FAILED_LOG_DIR"

for t in test/unit/*_verify.tscn test/unit/mecha/*_verify.tscn \
	test/unit/missile_lock_release_verify.tscn \
	test/unit/missile_salvo_execution_verify.tscn \
	test/unit/missile_lock_cone_sweep_verify.tscn \
	test/unit/missile_dual_trigger_contention_verify.tscn \
	test/unit/weapon_drop_side_effects_verify.tscn \
	test/unit/salvo_recoil_routing_verify.tscn; do
	[ -f "$t" ] || continue
	SELECTED=$((SELECTED + 1))
	name=$(basename "$t" .tscn)
	log="$FAILED_LOG_DIR/$name.log"
	res_path="res://${t#./}"
	timeout "$TEST_TIMEOUT" "$GODOT" --headless --path "$PROJECT_PATH" "$res_path" > "$log" 2>&1
	code=$?
	if [ "$code" -eq 0 ]; then
		PASS=$((PASS + 1))
		echo "PASS: $name"
	elif [ "$code" -eq 124 ]; then
		HANG=$((HANG + 1))
		ISSUES+=("HANG: $name")
		echo "HANG: $name (timed out after ${TEST_TIMEOUT}s)"
	elif [ "$code" -eq 2 ] && [ "$name" = "mecha_movement_windowed_verify" ]; then
		SKIP=$((SKIP + 1))
		echo "SKIP: $name (windowed test requires display server; headless unsuitable)"
	else
		FAIL=$((FAIL + 1))
		ISSUES+=("FAIL: $name (exit $code)")
		echo "FAIL: $name (exit $code)"
	fi
done

echo ""
echo "=== SUMMARY ==="
echo "SELECTED=$SELECTED PASS=$PASS FAIL=$FAIL HANG=$HANG SKIP=$SKIP"
if [ "$SELECTED" -eq 0 ]; then
	echo "ERROR: Zero test scenes were selected (no tests discovered or all candidate paths missing)."
	exit 1
fi
if [ "${#ISSUES[@]}" -gt 0 ]; then
	echo "Issues:"
	for issue in "${ISSUES[@]}"; do
		echo "  - $issue"
	done
	echo "Per-test logs kept in $FAILED_LOG_DIR"
	exit 1
fi
if [ "$SKIP" -gt 0 ]; then
	echo "All $PASS executed tests passed ($SKIP skipped)."
else
	echo "All $PASS tests passed."
fi

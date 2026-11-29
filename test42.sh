#!/bin/bash

set -u
export LC_ALL=C

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
RESET='\033[0m'

RANDOM_RUNS=20
FUNCTIONAL_SIZES=(10 100 500)
PERFORMANCE_SIZES=(100 500 1000 2000 5000)
ALGORITHMS=(--simple --medium --complex)
ALL_FLAGS=(--simple --medium --complex --adaptive)

TOTAL=0
ERRORS=0
VG_RUNS=0
VG_ERRORS=0
VG_AVAILABLE=0
BENCH_AVAILABLE=0
BONUS_AVAILABLE=0
NORM_AVAILABLE=0
NORM_STATUS="SKIP"
SKIP_VG=1
PS_STATUS=0
PS_BENCH=0
FD_ERROR=""

BASIC_STATUS="PENDING"
PARSING_STATUS="PENDING"
RANDOM_STATUS="PENDING"
PERFORMANCE_STATUS="PENDING"
COMPLEXITY_STATUS="PENDING"
BONUS_STATUS="PENDING"
VALGRIND_STATUS="PENDING"

SUPPORTED_ALGOS=()

TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/push_swap_tests.XXXXXX") || exit 1

cleanup()
{
	rm -rf "$TMP_DIR"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

CHECKER_SRC="$TMP_DIR/checker.c"
CHECKER_FAST="$TMP_DIR/checker_fast"
PS_OUT="$TMP_DIR/ps_out"
PS_ERR="$TMP_DIR/ps_err"
VG_LOG_DIR="$TMP_DIR/valgrind"
VG_ERROR_LOG="$TMP_DIR/valgrind_errors"
FAILED_TESTS="$TMP_DIR/failed_tests"
FAILED_DETAILS="$TMP_DIR/failed_details"
NORM_LOG="$TMP_DIR/norm.log"

mkdir -p "$VG_LOG_DIR"
: > "$VG_ERROR_LOG"
: > "$FAILED_TESTS"
: > "$FAILED_DETAILS"
: > "$NORM_LOG"

section()
{
	local title="$1"
	local status="${2:-}"

	printf "\n${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n"

	if [ -n "$status" ]; then
		printf "  %-27s %s\n" "$title" "$status"
	else
		printf "  %s\n" "$title"
	fi

	printf "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}\n"
}

subsection()
{
	printf "\n${YELLOW}%s${RESET}\n" "$1"
}

uppercase()
{
	printf '%s' "$1" | tr '[:lower:]' '[:upper:]'
}

pass()
{
	printf "  ${GREEN}[PASS]${RESET} %s\n" "$1"
	TOTAL=$((TOTAL + 1))
}

fail()
{
	printf "  ${RED}[FAIL]${RESET} %s\n" "$1"
	ERRORS=$((ERRORS + 1))
	TOTAL=$((TOTAL + 1))
	printf "%s\n" "$1" >> "$FAILED_TESTS"
}

skip()
{
	printf "  ${YELLOW}[SKIP]${RESET} %s\n" "$1"
}

timestamp()
{
	if command -v perl >/dev/null 2>&1; then
		perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'
	else
		printf '%s000\n' "$(date +%s)"
	fi
}

operation_count()
{
	awk 'END { print NR + 0 }' "$PS_OUT"
}

show_sequence()
{
	local numbers="$1"
	local -a values

	read -r -a values <<< "$numbers"

	if [ "${#values[@]}" -lt 10 ]; then
		printf "    INPUT  : %s\n" "$numbers"
	else
		printf "    INPUT  : [HIDDEN — %d NUMBERS]\n" "${#values[@]}"
	fi
}

record_failure_detail()
{
	local label="$1"
	local numbers="$2"
	local reason="$3"
	local status="$4"
	local -a values
	local input

	read -r -a values <<< "$numbers"

	if [ "${#values[@]}" -lt 10 ]; then
		input="$numbers"
	else
		input="[HIDDEN — ${#values[@]} NUMBERS]"
	fi

	printf "%s|%s|%s|%s\n" \
		"$label" "$input" "$reason" "$status" >> "$FAILED_DETAILS"
}

write_checker()
{
	cat > "$CHECKER_SRC" <<'EOF'
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <errno.h>
#include <limits.h>

typedef struct s_stack
{
	int		*data;
	size_t	head;
	size_t	len;
	size_t	cap;
}	t_stack;

static void	push_back(t_stack *s, int value)
{
	size_t	pos;

	pos = (s->head + s->len) % s->cap;
	s->data[pos] = value;
	s->len++;
}

static void	push_front(t_stack *s, int value)
{
	if (s->len >= s->cap)
		return ;
	s->head = (s->head + s->cap - 1) % s->cap;
	s->data[s->head] = value;
	s->len++;
}

static int	pop_front(t_stack *s)
{
	int	value;

	value = s->data[s->head];
	s->head = (s->head + 1) % s->cap;
	s->len--;
	return (value);
}

static void	swap_stack(t_stack *s)
{
	int		tmp;
	size_t	next;

	if (s->len < 2)
		return ;
	next = (s->head + 1) % s->cap;
	tmp = s->data[s->head];
	s->data[s->head] = s->data[next];
	s->data[next] = tmp;
}

static void	rotate_stack(t_stack *s)
{
	int		value;
	size_t	tail;

	if (s->len < 2)
		return ;
	value = s->data[s->head];
	tail = (s->head + s->len) % s->cap;
	s->head = (s->head + 1) % s->cap;
	s->data[tail] = value;
}

static void	reverse_stack(t_stack *s)
{
	int		value;
	size_t	tail;

	if (s->len < 2)
		return ;
	tail = (s->head + s->len - 1) % s->cap;
	value = s->data[tail];
	s->head = (s->head + s->cap - 1) % s->cap;
	s->data[s->head] = value;
}

static int	parse_values(int argc, char **argv, int **values,
		size_t *count)
{
	size_t	cap;
	size_t	i;
	char	*p;
	char	*end;
	long	value;

	cap = 1;
	i = 1;
	while (i < (size_t)argc)
		cap += strlen(argv[i++]) + 1;
	*values = malloc(cap * sizeof(int));
	if (!*values)
		return (0);
	*count = 0;
	i = 1;
	while (i < (size_t)argc)
	{
		p = argv[i++];
		while (*p)
		{
			while (*p && isspace((unsigned char)*p))
				p++;
			if (!*p)
				break ;
			errno = 0;
			value = strtol(p, &end, 10);
			if (end == p || errno == ERANGE || value < INT_MIN
				|| value > INT_MAX)
				return (0);
			if (*end && !isspace((unsigned char)*end))
				return (0);
			(*values)[(*count)++] = (int)value;
			p = end;
		}
	}
	return (*count > 0);
}

static int	execute(t_stack *a, t_stack *b, const char *op)
{
	int	value;

	if (!strcmp(op, "sa"))
		swap_stack(a);
	else if (!strcmp(op, "sb"))
		swap_stack(b);
	else if (!strcmp(op, "ss"))
		return (swap_stack(a), swap_stack(b), 1);
	else if (!strcmp(op, "pa"))
	{
		if (b->len)
		{
			value = pop_front(b);
			push_front(a, value);
		}
	}
	else if (!strcmp(op, "pb"))
	{
		if (a->len)
		{
			value = pop_front(a);
			push_front(b, value);
		}
	}
	else if (!strcmp(op, "ra"))
		rotate_stack(a);
	else if (!strcmp(op, "rb"))
		rotate_stack(b);
	else if (!strcmp(op, "rr"))
		return (rotate_stack(a), rotate_stack(b), 1);
	else if (!strcmp(op, "rra"))
		reverse_stack(a);
	else if (!strcmp(op, "rrb"))
		reverse_stack(b);
	else if (!strcmp(op, "rrr"))
		return (reverse_stack(a), reverse_stack(b), 1);
	else
		return (0);
	return (1);
}

int	main(int argc, char **argv)
{
	t_stack	a;
	t_stack	b;
	int		*values;
	size_t	count;
	size_t	i;
	char	op[16];

	values = NULL;
	a.data = NULL;
	b.data = NULL;
	if (!parse_values(argc, argv, &values, &count))
		return (free(values), 1);
	a.data = malloc((count + 1) * sizeof(int));
	b.data = malloc((count + 1) * sizeof(int));
	if (!a.data || !b.data)
		return (free(values), free(a.data), free(b.data), 1);
	a.head = 0;
	a.len = 0;
	a.cap = count + 1;
	b.head = 0;
	b.len = 0;
	b.cap = count + 1;
	i = 0;
	while (i < count)
		push_back(&a, values[i++]);
	free(values);
	while (scanf("%15s", op) == 1)
	{
		if (!execute(&a, &b, op))
			return (free(a.data), free(b.data), 1);
	}
	if (ferror(stdin) || b.len)
		return (free(a.data), free(b.data), 1);
	i = 0;
	while (i + 1 < a.len)
	{
		if (a.data[(a.head + i) % a.cap]
			> a.data[(a.head + i + 1) % a.cap])
			return (free(a.data), free(b.data), 1);
		i++;
	}
	free(a.data);
	free(b.data);
	return (0);
}
EOF

	cc -O2 -Wall -Wextra -Werror "$CHECKER_SRC" -o "$CHECKER_FAST"
}

record_vg_error()
{
	local label="$1"
	local log="$2"

	VG_ERRORS=$((VG_ERRORS + 1))
	printf "%s|%s\n" "$label" "$log" >> "$VG_ERROR_LOG"
}

run_valgrind()
{
	local label="$1"
	local log
	local status

	shift
	VG_RUNS=$((VG_RUNS + 1))
	log="$VG_LOG_DIR/run_$VG_RUNS.log"

	valgrind \
		--leak-check=full \
		--show-leak-kinds=all \
		--errors-for-leak-kinds=all \
		--error-exitcode=99 \
		--log-file="$log" \
		./push_swap "$@" >/dev/null 2>/dev/null

	status=$?

	if [ ! -s "$log" ] || ! grep -q "ERROR SUMMARY:" "$log"; then
		record_vg_error "$label: INCOMPLETE LOG" "$log"
	elif [ "$status" -eq 99 ] || \
		grep -Eq "ERROR SUMMARY: [1-9][0-9]* errors" "$log"; then
		record_vg_error "$label" "$log"
	elif [ "$status" -ge 128 ]; then
		record_vg_error "$label: INTERRUPTED" "$log"
	fi
}

run_ps()
{
	local label="$1"
	local arg

	shift
	FD_ERROR=""
	PS_BENCH=0

	for arg in "$@"
	do
		if [ "$arg" = "--bench" ]; then
			PS_BENCH=1
		fi
	done

	./push_swap "$@" > "$PS_OUT" 2> "$PS_ERR"
	PS_STATUS=$?

	if [ "$VG_AVAILABLE" -eq 1 ] && [ "$SKIP_VG" -eq 0 ]; then
		run_valgrind "$label" "$@"
	fi
}

validate_stdout()
{
	local operation

	while IFS= read -r operation || [ -n "$operation" ]
	do
		case "$operation" in
			sa|sb|ss|pa|pb|ra|rb|rr|rra|rrb|rrr)
				;;
			*)
				FD_ERROR="INVALID OUTPUT ON FD 1"
				return 1
				;;
		esac
	done < "$PS_OUT"

	return 0
}

validate_stderr()
{
	local bench="$1"
	local line

	if [ "$bench" -eq 0 ]; then
		if [ -s "$PS_ERR" ]; then
			FD_ERROR="UNEXPECTED OUTPUT ON FD 2"
			return 1
		fi
		return 0
	fi

	if [ ! -s "$PS_ERR" ]; then
		FD_ERROR="MISSING BENCH OUTPUT ON FD 2"
		return 1
	fi

	while IFS= read -r line
	do
		case "$line" in
			sa|sb|ss|pa|pb|ra|rb|rr|rra|rrb|rrr|Error)
				FD_ERROR="INVALID CONTENT ON FD 2"
				return 1
				;;
		esac
	done < "$PS_ERR"

	return 0
}

validate_success()
{
	local bench="$1"

	if [ "$PS_STATUS" -ne 0 ]; then
		FD_ERROR="UNEXPECTED EXIT STATUS: $PS_STATUS"
		return 1
	fi

	validate_stdout || return 1
	validate_stderr "$bench" || return 1
	return 0
}

validate_invalid()
{
	if [ "$PS_STATUS" -eq 0 ]; then
		FD_ERROR="INVALID INPUT ACCEPTED"
		return 1
	fi

	if [ -s "$PS_OUT" ]; then
		FD_ERROR="ERROR OUTPUT ON FD 1"
		return 1
	fi

	if ! printf 'Error\n' | cmp -s - "$PS_ERR"; then
		FD_ERROR="EXPECTED ERROR ON FD 2"
		return 1
	fi

	return 0
}

validate_no_arguments()
{
	if [ "$PS_STATUS" -ne 0 ]; then
		FD_ERROR="NO-ARGUMENT EXECUTION RETURNED $PS_STATUS"
		return 1
	fi

	if [ -s "$PS_OUT" ] || [ -s "$PS_ERR" ]; then
		FD_ERROR="UNEXPECTED OUTPUT WITHOUT ARGUMENTS"
		return 1
	fi

	return 0
}

internal_checker()
{
	"$CHECKER_FAST" "$@" < "$PS_OUT"
}

test_valid()
{
	local label="$1"
	local numbers

	shift
	numbers="$*"
	run_ps "$label" "$@"

	if ! validate_success 0; then
		fail "$label — $FD_ERROR"
		record_failure_detail "$label" "$numbers" "$FD_ERROR" "$PS_STATUS"
	elif ! internal_checker "$@"; then
		fail "$label — INCORRECT FINAL STACK"
		record_failure_detail "$label" "$numbers" \
			"INCORRECT FINAL STACK" "$PS_STATUS"
	else
		pass "$label"
	fi
}

test_invalid()
{
	local label="$1"
	local numbers

	shift
	numbers="$*"
	run_ps "$label" "$@"

	if validate_invalid; then
		pass "$label"
	else
		fail "$label — $FD_ERROR"
		record_failure_detail "$label" "$numbers" "$FD_ERROR" "$PS_STATUS"
	fi
}

test_no_arguments()
{
	run_ps "PARSING / NO ARGUMENTS"

	if validate_no_arguments; then
		pass "NO ARGUMENTS"
	else
		fail "NO ARGUMENTS — $FD_ERROR"
		record_failure_detail "NO ARGUMENTS" "" "$FD_ERROR" "$PS_STATUS"
	fi
}

detect_features()
{
	local flag
	local label

	section "0. FEATURE DETECTION"

	SKIP_VG=1

	for flag in "${ALL_FLAGS[@]}"
	do
		label="FEATURE / $flag"
		run_ps "$label" "$flag" 2 1

		if [ "$PS_STATUS" -eq 0 ] && validate_success 0; then
			SUPPORTED_ALGOS+=("$flag")
			printf "  ${GREEN}[AVAILABLE]${RESET} %s\n" "$flag"
		else
			printf "  ${YELLOW}[SKIP]${RESET} %s NOT SUPPORTED\n" "$flag"
		fi
	done

	run_ps "FEATURE / --bench" --bench 2 1

	if [ "$PS_STATUS" -eq 0 ] && validate_success 1; then
		BENCH_AVAILABLE=1
		printf "  ${GREEN}[AVAILABLE]${RESET} --bench\n"
	else
		printf "  ${YELLOW}[SKIP]${RESET} --bench NOT SUPPORTED\n"
	fi

	if [ "$BONUS_AVAILABLE" -eq 1 ]; then
		printf "  ${GREEN}[AVAILABLE]${RESET} ./checker\n"
	else
		printf "  ${YELLOW}[SKIP]${RESET} ./checker NOT FOUND\n"
	fi

	SKIP_VG=0
}

run_basic_tests()
{
	local before="$ERRORS"
	local vg_status

	vg_status="[VG: DISABLED]"
	if [ "$VG_AVAILABLE" -eq 1 ]; then
		vg_status="[VG: ENABLED]"
	fi

	section "1. BASIC FUNCTIONAL TESTS" "$vg_status"

	test_valid "ALREADY SORTED" 1 2 3 4 5
	test_valid "REVERSE ORDER" 5 4 3 2 1
	test_valid "SINGLE NUMBER" 42
	test_valid "NEGATIVE NUMBERS" -5 -1 -10 0 3
	test_valid "MIXED SIGNS" 10 -10 5 -5 0
	test_valid "TWO NUMBERS" 2 1
	test_valid "ALTERNATING ORDER" 1 5 2 4 3
	test_valid "LARGE VALUES" 2147483647 -2147483648 0

	if [ "$ERRORS" -eq "$before" ]; then
		BASIC_STATUS="PASS"
	else
		BASIC_STATUS="FAIL"
	fi
}

run_parsing_tests()
{
	local before="$ERRORS"
	local flag
	local vg_status

	vg_status="[VG: DISABLED]"
	if [ "$VG_AVAILABLE" -eq 1 ]; then
		vg_status="[VG: ENABLED]"
	fi

	section "2. PARSING TESTS" "$vg_status"

	subsection "INVALID CHARACTERS"

	test_invalid "ALPHABETIC INPUT" abc
	test_invalid "MIXED ALPHABETIC" 1 abc 3
	test_invalid "SUFFIX CHARACTERS" 123abc
	test_invalid "PREFIX CHARACTERS" abc123
	test_invalid "DECIMAL POINT" 3.14
	test_invalid "COMMA" 1,2
	test_invalid "SLASH" 1/2
	test_invalid "COLON" 1:2
	test_invalid "UNDERSCORE" 1_2
	test_invalid "AT SIGN" 1@2
	test_invalid "HASH" 1#2
	test_invalid "UNKNOWN OPTION" --unknown 1 2
	test_invalid "PARTIAL OPTION" --simp 1 2

	subsection "SIGNS"

	test_invalid "ONLY PLUS" +
	test_invalid "ONLY MINUS" -
	test_invalid "DOUBLE PLUS" ++1
	test_invalid "DOUBLE MINUS" --1
	test_invalid "PLUS THEN MINUS" +-1
	test_invalid "MINUS THEN PLUS" -+1
	test_invalid "TRAILING PLUS" 42+
	test_invalid "TRAILING MINUS" 42-
	test_invalid "SEPARATED PLUS" "+ 1"
	test_invalid "SEPARATED MINUS" "- 1"
	test_invalid "EMBEDDED SIGN" 1-2
	test_invalid "EMBEDDED PLUS" 1+2
	test_invalid "MULTIPLE SIGNS" 1--2

	subsection "INTEGER LIMITS"

	test_valid "INT MAX" 2147483647
	test_valid "INT MIN" -2147483648
	test_valid "POSITIVE ZERO" 0
	test_valid "NEGATIVE ZERO" -0
	test_valid "LEADING ZEROS" 00042
	test_valid "LEADING ZEROS AT MAX" 00000000002147483647
	test_invalid "ABOVE INT MAX" 2147483648
	test_invalid "BELOW INT MIN" -2147483649
	test_invalid "LARGE POSITIVE OVERFLOW" 999999999999999999999
	test_invalid "LARGE NEGATIVE OVERFLOW" -999999999999999999999
	test_invalid "POSITIVE OVERFLOW WITH SIGN" +2147483648
	test_invalid "NEGATIVE OVERFLOW WITH SIGN" -2147483649

	subsection "EMPTY INPUTS"

	test_invalid "EMPTY ARGUMENT" ""
	test_invalid "ONE SPACE" " "
	test_invalid "MULTIPLE SPACES" "   "
	test_invalid "EMPTY BETWEEN VALUES" 1 "" 2
	test_invalid "EMPTY BEFORE VALUES" "" 1 2
	test_invalid "EMPTY AFTER VALUES" 1 2 ""
	test_no_arguments

	subsection "WHITESPACE"

	test_valid "SPACE SEPARATED" "1 2 3"
	test_valid "LEADING SPACES" " 1 2"
	test_valid "TRAILING SPACES" "1 2 "
	test_valid "REPEATED SPACES" "1   2   3"
	test_valid "TABS" $'1\t2\t3'
	test_valid "NEWLINES" $'1\n2\n3'
	test_valid "CARRIAGE RETURNS" $'1\r2\r3'
	test_valid "VERTICAL TABS" $'1\v2'
	test_valid "FORM FEEDS" $'1\f2'
	test_valid "MIXED WHITESPACE" $' 1\t\n 2\r 3 '

	subsection "DUPLICATES"

	test_invalid "SIMPLE DUPLICATE" 1 1
	test_invalid "DUPLICATE AT END" 1 2 3 1
	test_invalid "ALL EQUAL" 5 5 5
	test_invalid "DUPLICATE ZERO" 0 0
	test_invalid "ZERO FORMATS" 0 00
	test_invalid "LEADING ZERO DUPLICATE" 01 1
	test_invalid "SIGNED DUPLICATE" +1 1
	test_invalid "NEGATIVE DUPLICATE" -1 -01
	test_invalid "DUPLICATE IN ONE ARGUMENT" "1 2 1"
	test_invalid "DUPLICATE ACROSS ARGUMENTS" "1 2" "3 2"
	test_invalid "DUPLICATE ACROSS STRINGS" "001" 1
	test_invalid "DUPLICATE WITH PLUS" +42 42
	test_invalid "DUPLICATE WITH MINUS" -42 -042

	subsection "FLAG COMBINATIONS"

	for flag in "${SUPPORTED_ALGOS[@]}"
	do
		test_invalid "REPEATED $flag" "$flag" "$flag" 2 3 4
	done

	if [ "$ERRORS" -eq "$before" ]; then
		PARSING_STATUS="PASS"
	else
		PARSING_STATUS="FAIL"
	fi
}

generate_cases()
{
	local size
	local sample
	local file

	if ! command -v shuf >/dev/null 2>&1; then
		printf "  ${RED}[FAIL]${RESET} SHUF NOT AVAILABLE\n"
		return 1
	fi

	for size in 10 100 500 1000 2000 5000
	do
		file="$TMP_DIR/cases_$size"
		: > "$file"

		for ((sample = 1; sample <= RANDOM_RUNS; sample++))
		do
			shuf -i 0-200000 -n "$size" |
				awk '{ print $1 - 100000 }' |
				paste -sd ' ' - >> "$file"

			if [ $? -ne 0 ]; then
				return 1
			fi
		done
	done

	return 0
}

run_random_functional()
{
	local mode="$1"
	local size
	local sample
	local numbers
	local passed
	local failed
	local operations
	local total_ops
	local worst_ops
	local start
	local end
	local elapsed
	local total_time
	local average_ops
	local average_time
	local label
	local reason
	local -a args

	subsection "RANDOM FUNCTIONAL — $(uppercase "$mode")"
	printf "  Samples per size: %d\n" "$RANDOM_RUNS"
	printf "  %-8s | %-10s | %-10s | %-10s | %-10s | %-10s | %s\n" \
		"SIZE" "PASSED/TOTAL" "FAILED" "AVG OPS" "WORST" "AVG TIME" "EFFICIENCY"

	SKIP_VG=1

	for size in "${FUNCTIONAL_SIZES[@]}"
	do
		passed=0
		failed=0
		total_ops=0
		worst_ops=0
		total_time=0

		for ((sample = 1; sample <= RANDOM_RUNS; sample++))
		do
			numbers=$(sed -n "${sample}p" "$TMP_DIR/cases_$size")
			read -r -a args <<< "$numbers"

			start=$(timestamp)
			run_ps "RANDOM / $mode / $size / $sample" "$mode" "${args[@]}"
			end=$(timestamp)
			elapsed=$((end - start))
			total_time=$((total_time + elapsed))

			reason=""

			if validate_success 0; then
				if internal_checker "${args[@]}"; then
					operations=$(operation_count)
					total_ops=$((total_ops + operations))
					passed=$((passed + 1))

					if [ "$operations" -gt "$worst_ops" ]; then
						worst_ops=$operations
					fi
				else
					reason="INCORRECT FINAL STACK OR INVALID OPERATIONS"
				fi
			else
				reason="$FD_ERROR"
			fi

			if [ -n "$reason" ]; then
				failed=$((failed + 1))
				record_failure_detail \
					"RANDOM / $mode / $size / $sample" \
					"$numbers" "$reason" "$PS_STATUS"
			fi
		done

		average_ops=0
		average_time="0.0000"

		if [ "$passed" -gt 0 ]; then
			average_ops=$((total_ops / passed))
		fi

		average_time=$(awk -v ms="$total_time" -v n="$RANDOM_RUNS" \
			'BEGIN { printf "%.4f", ms / n / 1000 }')

		label=$(efficiency_label "$mode" "$size" "$average_ops")

		printf "  %-8s | %4d / %-5d | %-10d | %-10d | %-10d | %-10s | " \
			"$size" "$passed" "$RANDOM_RUNS" "$failed" \
			"$average_ops" "$worst_ops" "$average_time"

		print_efficiency "$label"
		printf "\n"

		TOTAL=$((TOTAL + RANDOM_RUNS))
		ERRORS=$((ERRORS + failed))
	done

	SKIP_VG=0
}

run_all_random_functional()
{
	local mode
	local found=0
	local before="$ERRORS"

	section "5. RANDOM FUNCTIONAL TESTS" "[VG: DISABLED]"

	for mode in "${ALGORITHMS[@]}"
	do
		if [[ " ${SUPPORTED_ALGOS[*]} " == *" $mode "* ]]; then
			found=1
			run_random_functional "$mode"
		else
			skip "RANDOM FUNCTIONAL $mode — NOT SUPPORTED"
		fi
	done

	if [ "$found" -eq 0 ]; then
		skip "NO INDIVIDUAL ALGORITHM FLAGS AVAILABLE"
	fi

	if [ "$ERRORS" -eq "$before" ]; then
		RANDOM_STATUS="PASS"
	else
		RANDOM_STATUS="FAIL"
	fi
}

performance_samples()
{
	local mode="$1"
	local size="$2"

	case "$mode:$size" in
		--simple:100) printf 20 ;;
		--simple:500) printf 15 ;;
		--simple:1000) printf 5 ;;
		--simple:2000) printf 3 ;;
		--simple:5000) printf 2 ;;
		--medium:100) printf 20 ;;
		--medium:500) printf 20 ;;
		--medium:1000) printf 12 ;;
		--medium:2000) printf 10 ;;
		--medium:5000) printf 5 ;;
		--complex:100) printf 20 ;;
		--complex:500) printf 20 ;;
		--complex:1000) printf 15 ;;
		--complex:2000) printf 12 ;;
		--complex:5000) printf 8 ;;
	esac
}

performance_total()
{
	local mode="$1"
	local size
	local total=0
	local samples

	for size in "${PERFORMANCE_SIZES[@]}"
	do
		samples=$(performance_samples "$mode" "$size")
		total=$((total + samples))
	done

	printf "%d" "$total"
}

total_performance_runs()
{
	local mode
	local total=0

	for mode in "${ALGORITHMS[@]}"
	do
		if [[ " ${SUPPORTED_ALGOS[*]} " == *" $mode "* ]]; then
			total=$((total + $(performance_total "$mode")))
		fi
	done

	printf "%d" "$total"
}

progress_bar()
{
	local current="$1"
	local maximum="$2"
	local filled
	local empty
	local i

	filled=$((current * 12 / maximum))
	empty=$((12 - filled))

	printf "\r    ["

	i=0
	while [ "$i" -lt "$filled" ]
	do
		printf "█"
		i=$((i + 1))
	done

	i=0
	while [ "$i" -lt "$empty" ]
	do
		printf "░"
		i=$((i + 1))
	done

	printf "] %3d%%  %d/%d" \
		"$((current * 100 / maximum))" "$current" "$maximum"
}

efficiency_limit()
{
	local mode="$1"
	local size="$2"
	local tier="$3"
	local base
	local exponent
	local factor

	case "$tier" in
		EXCELLENT) base=5500 ;;
		GOOD) base=8000 ;;
		AVERAGE) base=12000 ;;
		*) printf 0; return ;;
	esac

	case "$mode" in
		--simple)
			exponent=2
			;;
		--medium)
			exponent=1.5
			;;
		--complex)
			exponent="nlogn"
			;;
		*)
			printf 0
			return
			;;
	esac

	factor=$(awk -v n="$size" -v p="$exponent" '
		BEGIN {
			if (p == "nlogn")
				printf "%.12f", n * log(n) / (500 * log(500));
			else
				printf "%.12f", (n / 500) ^ p;
		}')

	awk -v base="$base" -v factor="$factor" \
		'BEGIN { printf "%.0f", base * factor }'
}

efficiency_label()
{
	local mode="$1"
	local size="$2"
	local average="$3"
	local excellent
	local good
	local average_limit

	case "$size" in
		100)
			excellent=700
			good=1500
			average_limit=2000
			;;
		500)
			excellent=5500
			good=8000
			average_limit=12000
			;;
		*)
			excellent=$(efficiency_limit "$mode" "$size" EXCELLENT)
			good=$(efficiency_limit "$mode" "$size" GOOD)
			average_limit=$(efficiency_limit "$mode" "$size" AVERAGE)
			;;
	esac

	if [ "$average" -lt "$excellent" ]; then
		printf "EXCELLENT"
	elif [ "$average" -lt "$good" ]; then
		printf "GOOD"
	elif [ "$average" -lt "$average_limit" ]; then
		printf "AVERAGE"
	else
		printf "POOR"
	fi
}

print_efficiency()
{
	local label="$1"

	case "$label" in
		EXCELLENT)
			printf "${GREEN}[EXCELLENT]${RESET}"
			;;
		GOOD)
			printf "${GREEN}[GOOD]${RESET}"
			;;
		AVERAGE)
			printf "${YELLOW}[AVERAGE]${RESET}"
			;;
		POOR)
			printf "${RED}[POOR]${RESET}"
			;;
		*)
			printf "${YELLOW}[PENDING]${RESET}"
			;;
	esac
}

run_performance_algorithm()
{
	local mode="$1"
	local name="${mode#--}"
	local display_name
	local size
	local samples
	local sample
	local numbers
	local operations
	local total_ops
	local worst_ops
	local successful
	local failed
	local start
	local end
	local elapsed
	local total_time
	local average_ops
	local average_time
	local bench
	local result
	local label
	local reason
	local -a args

	display_name=$(uppercase "$name")
	bench=0

	if [ "$BENCH_AVAILABLE" -eq 1 ]; then
		bench=1
	fi

	SKIP_VG=1

	for size in "${PERFORMANCE_SIZES[@]}"
	do
		samples=$(performance_samples "$mode" "$size")
		sample=0
		total_ops=0
		worst_ops=0
		successful=0
		failed=0
		total_time=0

		printf "\n  %s — %s NUMBERS — %s SAMPLES\n" \
			"$display_name" "$size" "$samples"
		printf "    [░░░░░░░░░░░░]   0%%  0/%s" "$samples"

		while [ "$sample" -lt "$samples" ]
		do
			sample=$((sample + 1))
			numbers=$(sed -n "${sample}p" "$TMP_DIR/cases_$size")
			read -r -a args <<< "$numbers"

			start=$(timestamp)

			if [ "$bench" -eq 1 ]; then
				run_ps "PERFORMANCE / $mode / $size / $sample" \
					--bench "$mode" "${args[@]}"
			else
				run_ps "PERFORMANCE / $mode / $size / $sample" \
					"$mode" "${args[@]}"
			fi

			end=$(timestamp)
			elapsed=$((end - start))
			total_time=$((total_time + elapsed))

			reason=""

			if validate_success "$bench"; then
				if internal_checker "${args[@]}"; then
					operations=$(operation_count)
					total_ops=$((total_ops + operations))
					successful=$((successful + 1))

					if [ "$operations" -gt "$worst_ops" ]; then
						worst_ops=$operations
					fi
				else
					reason="INCORRECT FINAL STACK OR INVALID OPERATIONS"
				fi
			else
				reason="$FD_ERROR"
			fi

			if [ -n "$reason" ]; then
				failed=$((failed + 1))
				record_failure_detail \
					"PERFORMANCE / $mode / $size / $sample" \
					"$numbers" "$reason" "$PS_STATUS"
			fi

			progress_bar "$sample" "$samples"
			TOTAL=$((TOTAL + 1))
		done

		printf "\n"

		average_ops=0
		average_time="0.0000"

		if [ "$successful" -gt 0 ]; then
			average_ops=$((total_ops / successful))
		fi

		average_time=$(awk -v ms="$total_time" -v n="$samples" \
			'BEGIN { printf "%.4f", ms / n / 1000 }')

		result="$TMP_DIR/result_${name}_${size}"

		printf "%s|%s|%s|%s|%s\n" \
			"$average_ops" "$worst_ops" "$average_time" \
			"$successful" "$failed" > "$result"

		label=$(efficiency_label "$mode" "$size" "$average_ops")

		printf "    AVG OPS: %-8s | WORST: %-8s | AVG TIME: %ss | " \
			"$average_ops" "$worst_ops" "$average_time"
		printf "PASS: %s/%s | " "$successful" "$samples"
		print_efficiency "$label"
		printf "\n"

		ERRORS=$((ERRORS + failed))
	done

	SKIP_VG=0
}

show_performance_configuration()
{
	local mode
	local total
	local all_total
	local samples_100
	local samples_500
	local samples_1000
	local samples_2000
	local samples_5000

	section "6. PERFORMANCE" "[VG: DISABLED]"

	printf "  SIZES      : 100 / 500 / 1000 / 2000 / 5000\n"
	all_total=$(total_performance_runs)
	printf "  TOTAL RUNS : %d\n\n" "$all_total"

	printf "  %-10s %6s %6s %6s %6s %6s %6s\n" \
		"ALGORITHM" "RUNS" "100" "500" "1000" "2000" "5000"
	printf "  ---------------------------------------------------------\n"

	for mode in "${ALGORITHMS[@]}"
	do
		if [[ " ${SUPPORTED_ALGOS[*]} " == *" $mode "* ]]; then
			total=$(performance_total "$mode")
			samples_100=$(performance_samples "$mode" 100)
			samples_500=$(performance_samples "$mode" 500)
			samples_1000=$(performance_samples "$mode" 1000)
			samples_2000=$(performance_samples "$mode" 2000)
			samples_5000=$(performance_samples "$mode" 5000)

			if [ "$mode" = "--simple" ]; then
				printf "  %-10s %6d %6s %6s %6s %6s %6s\n" \
					"SIMPLE" "$total" "20" "15" "X5" "X3" "2"
			else
				printf "  %-10s %6d %6d %6d %6d %6d %6d\n" \
					"$(uppercase "${mode#--}")" "$total" \
					"$samples_100" "$samples_500" "$samples_1000" \
					"$samples_2000" "$samples_5000"
			fi
		else
			printf "  %-10s %6s\n" \
				"$(uppercase "${mode#--}")" "[SKIP]"
		fi
	done

	printf "  ---------------------------------------------------------\n"
}

show_performance_table()
{
	local mode
	local name
	local size
	local average
	local worst
	local time
	local successful
	local failed
	local label
	local display_name
	local samples

	section "7. PERFORMANCE RESULTS"

	printf "  %-10s | %6s | %10s | %10s | %10s | %7s | %s\n" \
		"ALGORITHM" "SIZE" "AVG OPS" "WORST OPS" "AVG TIME" \
		"PASSED" "EFFICIENCY"
	printf "  --------------------------------------------------------------------------------\n"

	for mode in "${ALGORITHMS[@]}"
	do
		if [[ " ${SUPPORTED_ALGOS[*]} " != *" $mode "* ]]; then
			continue
		fi

		name="${mode#--}"
		display_name=$(uppercase "$name")

		for size in "${PERFORMANCE_SIZES[@]}"
		do
			IFS='|' read -r average worst time successful failed \
				< "$TMP_DIR/result_${name}_${size}"

			samples=$(performance_samples "$mode" "$size")
			label=$(efficiency_label "$mode" "$size" "$average")

			printf "  %-10s | %6d | %10d | %10d | %9ss | %3d/%-3d | " \
				"$display_name" "$size" "$average" "$worst" \
				"$time" "$successful" "$samples"

			print_efficiency "$label"
			printf "\n"
		done

		printf "  --------------------------------------------------------------------------------\n"
	done
}

check_complexity()
{
	local mode="$1"
	local name="${mode#--}"
	local display_name
	local lower
	local upper
	local expected
	local avg_small
	local avg_large
	local exponent
	local result

	display_name=$(uppercase "$name")

	case "$mode" in
		--simple)
			expected="O(n²)"
			lower=1.70
			upper=2.30
			;;
		--medium)
			expected="O(n√n)"
			lower=1.25
			upper=1.75
			;;
		--complex)
			expected="O(n log n)"
			lower=0.85
			upper=1.35
			;;
		*)
			return
			;;
	esac

	IFS='|' read -r avg_small _ _ _ _ \
		< "$TMP_DIR/result_${name}_100"
	IFS='|' read -r avg_large _ _ _ _ \
		< "$TMP_DIR/result_${name}_5000"

	if [ "$avg_small" -le 0 ] || [ "$avg_large" -le 0 ]; then
		printf "  %-10s | %-12s | %-13s | %-8s | " \
			"$display_name" "$expected" "$lower–$upper" "-"
		printf "${YELLOW}[PENDING]${RESET}\n"
		return
	fi

	exponent=$(awk -v a="$avg_small" -v b="$avg_large" \
		'BEGIN { printf "%.2f", log(b/a) / log(50) }')

	result=$(awk -v e="$exponent" -v lo="$lower" -v hi="$upper" \
		'BEGIN {
			if (e >= lo && e <= hi) print "PASS";
			else print "FAIL";
		}')

	printf "  %-10s | %-12s | %-13s | %-8s | " \
		"$display_name" "$expected" "$lower–$upper" "$exponent"

	if [ "$result" = "PASS" ]; then
		printf "${GREEN}[PASS]${RESET}\n"
	else
		printf "${RED}[FAIL]${RESET}\n"
		ERRORS=$((ERRORS + 1))
		TOTAL=$((TOTAL + 1))
		record_failure_detail "COMPLEXITY / $mode" "" \
			"EXPECTED EXPONENT $lower–$upper / RECEIVED $exponent" "N/A"
	fi
}

run_performance()
{
	local mode
	local before="$ERRORS"
	local complexity_before

	show_performance_configuration

	SKIP_VG=1

	if ! generate_cases; then
		fail "PERFORMANCE CASE GENERATION"
		record_failure_detail "PERFORMANCE CASE GENERATION" "" \
			"SHUF NOT AVAILABLE OR CASE GENERATION FAILED" "N/A"
		PERFORMANCE_STATUS="FAIL"
		SKIP_VG=0
		return
	fi

	for mode in "${ALGORITHMS[@]}"
	do
		if [[ " ${SUPPORTED_ALGOS[*]} " == *" $mode "* ]]; then
			run_performance_algorithm "$mode"
		else
			skip "PERFORMANCE $mode — NOT SUPPORTED"
		fi
	done

	show_performance_table

	section "8. EMPIRICAL COMPLEXITY"

	printf "  %-10s | %-12s | %-13s | %-8s | %s\n" \
		"ALGORITHM" "EXPECTED" "ACCEPTED RANGE" "MEASURED" "STATUS"
	printf "  -----------------------------------------------------------------\n"

	complexity_before="$ERRORS"

	for mode in "${ALGORITHMS[@]}"
	do
		if [[ " ${SUPPORTED_ALGOS[*]} " == *" $mode "* ]]; then
			check_complexity "$mode"
		fi
	done

	printf "  -----------------------------------------------------------------\n"
	printf "  SAMPLE SIZES: 100 → 5000\n"

	if [ "$ERRORS" -eq "$complexity_before" ]; then
		COMPLEXITY_STATUS="PASS"
	else
		COMPLEXITY_STATUS="FAIL"
	fi

	if [ "$ERRORS" -eq "$before" ]; then
		PERFORMANCE_STATUS="PASS"
	else
		PERFORMANCE_STATUS="FAIL"
	fi

	SKIP_VG=0
}

test_bonus_case()
{
	local label="$1"
	local expected
	local actual
	local status
	local numbers="$2"

	shift 2

	: > "$TMP_DIR/bonus_operations"

	if [ "$label" = "BONUS SA" ]; then
		printf 'sa\n' > "$TMP_DIR/bonus_operations"
	fi

	cp "$TMP_DIR/bonus_operations" "$PS_OUT"

	if internal_checker "$@"; then
		expected="OK"
	else
		expected="KO"
	fi

	./checker "$@" < "$TMP_DIR/bonus_operations" \
		> "$TMP_DIR/checker_out" 2> "$TMP_DIR/checker_err"
	status=$?
	actual=$(cat "$TMP_DIR/checker_out")

	if [ "$status" -eq 0 ] && [ "$actual" = "$expected" ] \
		&& [ ! -s "$TMP_DIR/checker_err" ]; then
		pass "$label — INTERNAL CHECKER MATCH"
	else
		fail "$label — CHECKER MISMATCH"
		record_failure_detail "$label" "$numbers" \
			"EXPECTED $expected / RECEIVED $actual" "$status"
	fi
}

test_bonus_checker()
{
	local before="$ERRORS"

	section "9. BONUS CHECKER"

	if [ "$BONUS_AVAILABLE" -eq 0 ]; then
		skip "./CHECKER NOT FOUND"
		BONUS_STATUS="SKIP"
		return
	fi

	test_bonus_case "BONUS ALREADY SORTED" "1 2 3" 1 2 3
	test_bonus_case "BONUS SA" "2 1" 2 1
	test_bonus_case "BONUS UNSORTED" "2 1" 2 1

	if [ "$ERRORS" -eq "$before" ]; then
		BONUS_STATUS="PASS"
	else
		BONUS_STATUS="FAIL"
	fi
}

run_norminette()
{
	local file
	local files
	local checked=0
	local errors=0
	local status=0

	section "3. NORMINETTE"

	if [ "$NORM_AVAILABLE" -eq 0 ]; then
		skip "NORMINETTE NOT INSTALLED"
		NORM_STATUS="SKIP"
		return
	fi

	find . -type f \( -name "*.c" -o -name "*.h" \) \
		-not -path "./.git/*" > "$TMP_DIR/sources"

	if [ ! -s "$TMP_DIR/sources" ]; then
		skip "NO C FILES FOUND"
		NORM_STATUS="SKIP"
		return
	fi

	: > "$NORM_LOG"
	files=$(wc -l < "$TMP_DIR/sources" | tr -d ' ')

	while IFS= read -r file
	do
		checked=$((checked + 1))
		printf "\nFILE: %s\n" "$file" >> "$NORM_LOG"
		norminette "$file" >> "$NORM_LOG" 2>&1
		if [ $? -ne 0 ]; then
			status=1
		fi
	done < "$TMP_DIR/sources"

	errors=$(grep -c '^Error:' "$NORM_LOG" || true)
	TOTAL=$((TOTAL + 1))

	printf "  %-18s: %s\n" "Files found" "$files"
	printf "  %-18s: %s\n" "Files checked" "$checked"
	printf "  %-18s: %s\n" "Errors" "$errors"

	if [ "$status" -eq 0 ] && [ "$errors" -eq 0 ]; then
		NORM_STATUS="PASS"
		printf "  ${GREEN}[PASS]${RESET} NORMINETTE\n"
	else
		NORM_STATUS="FAIL"
		ERRORS=$((ERRORS + 1))
		printf "  ${RED}[FAIL]${RESET} NORMINETTE\n"
		record_failure_detail "NORMINETTE" "" \
			"ERRORS FOUND — SEE NORMINETTE LOG BELOW" "N/A"
	fi
}

show_valgrind_report()
{
	local label
	local log
	local lost_bytes=0
	local current_lost

	section "4. VALGRIND REPORT"

	if [ "$VG_AVAILABLE" -eq 0 ]; then
		skip "VALGRIND NOT INSTALLED"
		VALGRIND_STATUS="SKIP"
		return
	fi

	while IFS='|' read -r label log
	do
		if [ -f "$log" ]; then
			current_lost=$(awk '
				/definitely lost:/ {
					gsub(/,/, "", $4);
					total += $4
				}
				/indirectly lost:/ {
					gsub(/,/, "", $4);
					total += $4
				}
				/possibly lost:/ {
					gsub(/,/, "", $4);
					total += $4
				}
				END { print total + 0 }
			' "$log")
			lost_bytes=$((lost_bytes + current_lost))
		fi
	done < "$VG_ERROR_LOG"

	printf "  Executions checked       : %d\n" "$VG_RUNS"
	printf "  Executions with errors   : %d\n" "$VG_ERRORS"
	printf "  Lost bytes in failed logs: %d\n" "$lost_bytes"

	if [ "$VG_ERRORS" -eq 0 ]; then
		printf "  ${GREEN}[PASS]${RESET}\n"
		VALGRIND_STATUS="PASS"
		return
	fi

	printf "  ${RED}[FAIL]${RESET}\n"
	VALGRIND_STATUS="FAIL"

	TOTAL=$((TOTAL + VG_ERRORS))
	ERRORS=$((ERRORS + VG_ERRORS))

	while IFS='|' read -r label log
	do
		record_failure_detail "VALGRIND / $label" "" \
			"MEMORY ERRORS — SEE VALGRIND LOG" "99"
	done < "$VG_ERROR_LOG"
}

print_status()
{
	local label="$1"
	local status="$2"

	printf "  %-20s " "$label"

	case "$status" in
		PASS)
			printf "${GREEN}[PASS]${RESET}\n"
			;;
		FAIL)
			printf "${RED}[FAIL]${RESET}\n"
			;;
		SKIP)
			printf "${YELLOW}[SKIP]${RESET}\n"
			;;
		*)
			printf "${YELLOW}[%s]${RESET}\n" "$status"
			;;
	esac
}

show_error_details()
{
	local index=0
	local label
	local input
	local result
	local status
	local log

	if [ ! -s "$FAILED_DETAILS" ] \
		&& [ ! -s "$VG_ERROR_LOG" ] \
		&& [ ! -s "$NORM_LOG" ]; then
		return
	fi

	section "11. ERROR DETAILS"

	while IFS='|' read -r label input result status
	do
		index=$((index + 1))

		printf "\n  [%02d] %s\n" "$index" "$label"
		printf "       INPUT  : %s\n" "$input"
		printf "       RESULT : %s\n" "$result"
		printf "       EXIT   : %s\n" "$status"
	done < "$FAILED_DETAILS"

	if [ "$VG_ERRORS" -gt 0 ]; then
		while IFS='|' read -r label log
		do
			printf "\n  VALGRIND LOG: %s\n" "$label"
			if [ -f "$log" ]; then
				grep -E \
					"==.*(Invalid|uninitialised|definitely lost|indirectly lost|possibly lost|ERROR SUMMARY:)" \
					"$log" || true
			fi
		done < "$VG_ERROR_LOG"
	fi

	if [ "$NORM_STATUS" = "FAIL" ] && [ -s "$NORM_LOG" ]; then
		printf "\n  NORMINETTE LOG\n"
		cat "$NORM_LOG"
	fi
}

final_report()
{
	local skipped=0

	section "10. FINAL REPORT"

	print_status "BASIC FUNCTIONAL" "$BASIC_STATUS"
	print_status "PARSING" "$PARSING_STATUS"
	print_status "NORMINETTE" "$NORM_STATUS"
	print_status "VALGRIND" "$VALGRIND_STATUS"
	print_status "RANDOM FUNCTIONAL" "$RANDOM_STATUS"
	print_status "PERFORMANCE" "$PERFORMANCE_STATUS"
	print_status "COMPLEXITY" "$COMPLEXITY_STATUS"
	print_status "BONUS CHECKER" "$BONUS_STATUS"

	printf "\n  Total tests : %d\n" "$TOTAL"
	printf "  Passed      : %d\n" "$((TOTAL - ERRORS))"
	printf "  Failed      : %d\n" "$ERRORS"

	if [ "$BONUS_STATUS" = "SKIP" ]; then
		skipped=$((skipped + 1))
	fi
	if [ "$NORM_STATUS" = "SKIP" ]; then
		skipped=$((skipped + 1))
	fi
	if [ "$VALGRIND_STATUS" = "SKIP" ]; then
		skipped=$((skipped + 1))
	fi

	printf "  Skipped     : %d\n" "$skipped"

	if [ "$ERRORS" -eq 0 ] && [ ! -s "$FAILED_DETAILS" ]; then
		printf "\n  ${GREEN}ALL TESTS PASSED${RESET}\n"
	else
		show_error_details
	fi
}

section "BUILD"

if make all > "$TMP_DIR/build.log" 2>&1; then
	printf "  ${GREEN}[PASS]${RESET} MAKE ALL\n"
else
	printf "  ${RED}[FAIL]${RESET} MAKE ALL\n"
	cat "$TMP_DIR/build.log"
	exit 1
fi

write_checker || exit 1
chmod +x "$CHECKER_FAST"

if command -v valgrind >/dev/null 2>&1; then
	VG_AVAILABLE=1
fi

if command -v norminette >/dev/null 2>&1; then
	NORM_AVAILABLE=1
fi

if [ -x ./checker ]; then
	BONUS_AVAILABLE=1
fi

detect_features
run_basic_tests
run_parsing_tests
run_norminette
show_valgrind_report

if generate_cases; then
	run_all_random_functional
else
	fail "RANDOM CASE GENERATION"
	record_failure_detail "RANDOM CASE GENERATION" "" \
		"SHUF NOT AVAILABLE OR CASE GENERATION FAILED" "N/A"
	RANDOM_STATUS="FAIL"
fi

run_performance
test_bonus_checker
final_report

if [ "$ERRORS" -gt 0 ]; then
	exit 1
fi

exit 0
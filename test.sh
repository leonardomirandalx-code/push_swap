
#!/bin/bash

set -u
export LC_ALL=C

make all || exit 1

TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/push_swap_tests.XXXXXX") || exit 1
trap 'rm -rf "$TMP_DIR"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

CHECKER_SRC="$TMP_DIR/checker.c"
CHECKER_FAST="$TMP_DIR/checker_fast"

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
	int	tmp;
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

cc -O2 -Wall -Wextra -Werror "$CHECKER_SRC" -o "$CHECKER_FAST" || exit 1
chmod +x "$CHECKER_FAST"

RANDOM_RUNS=20
FUNCTIONAL_SIZES=(10 100 500)
PERFORMANCE_SIZES=(100 500 1000 2000)
ALGORITHMS=(--simple --medium --complex)
ALL_FLAGS=(--simple --medium --complex --adaptive)

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
RESET='\033[0m'

TOTAL=0
ERRORS=0
VG_RUNS=0
VG_ERRORS=0
VG_AVAILABLE=0
BENCH_AVAILABLE=0
BONUS_AVAILABLE=0
NORM_AVAILABLE=0
NORM_STATUS="SKIP"
SKIP_VG=0
PS_STATUS=0
PS_BENCH=0
FD_ERROR=""
SUPPORTED_ALGOS=()

PS_OUT="$TMP_DIR/ps_out"
PS_ERR="$TMP_DIR/ps_err"
VG_LOG_DIR="$TMP_DIR/valgrind"
VG_ERROR_LOG="$TMP_DIR/valgrind_errors"
FAILED_TESTS="$TMP_DIR/failed_tests"

mkdir -p "$VG_LOG_DIR"
: > "$VG_ERROR_LOG"
: > "$FAILED_TESTS"

if command -v valgrind >/dev/null 2>&1; then
	VG_AVAILABLE=1
fi

if command -v norminette >/dev/null 2>&1; then
	NORM_AVAILABLE=1
fi

if [ -x ./checker ]; then
	BONUS_AVAILABLE=1
fi

section()
{
	printf "\n${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n"
	printf "  %s\n" "$1"
	printf "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}\n"
}

subsection()
{
	printf "\n${YELLOW}%s${RESET}\n" "$1"
}

pass()
{
	printf "  ${GREEN}PASS${RESET} %s\n" "$1"
	TOTAL=$((TOTAL + 1))
}

fail()
{
	printf "  ${RED}FAIL${RESET} %s\n" "$1"
	ERRORS=$((ERRORS + 1))
	TOTAL=$((TOTAL + 1))
	printf "%s\n" "$1" >> "$FAILED_TESTS"
}

skip()
{
	printf "  ${YELLOW}SKIP${RESET} %s\n" "$1"
}

timestamp()
{
	date +%s%N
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
		printf "    INPUT: %s\n" "$numbers"
	else
		printf "    INPUT: [HIDDEN — %d NUMBERS]\n" "${#values[@]}"
	fi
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

	shift
	run_ps "$label" "$@"

	if ! validate_success 0; then
		fail "$label — $FD_ERROR"
	elif ! internal_checker "$@"; then
		fail "$label — INCORRECT FINAL STACK"
	else
		pass "$label"
	fi
}

test_invalid()
{
	local label="$1"

	shift
	run_ps "$label" "$@"

	if validate_invalid; then
		pass "$label"
	else
		fail "$label — $FD_ERROR"
	fi
}

test_no_arguments()
{
	run_ps "PARSING / NO ARGUMENTS"

	if validate_no_arguments; then
		pass "NO ARGUMENTS"
	else
		fail "NO ARGUMENTS — $FD_ERROR"
	fi
}

detect_features()
{
	local flag
	local label

	section "0. FEATURE DETECTION"

	for flag in "${ALL_FLAGS[@]}"
	do
		label="FEATURE / $flag"
		run_ps "$label" "$flag" 2 1

		if [ "$PS_STATUS" -eq 0 ] && validate_success 0; then
			SUPPORTED_ALGOS+=("$flag")
			printf "  ${GREEN}AVAILABLE${RESET} %s\n" "$flag"
		else
			printf "  ${YELLOW}SKIP${RESET} %s NOT SUPPORTED\n" "$flag"
		fi
	done

	run_ps "FEATURE / --bench" --bench 2 1

	if [ "$PS_STATUS" -eq 0 ] && validate_success 1; then
		BENCH_AVAILABLE=1
		printf "  ${GREEN}AVAILABLE${RESET} --bench\n"
	else
		printf "  ${YELLOW}SKIP${RESET} --bench NOT SUPPORTED\n"
	fi

	if [ "$BONUS_AVAILABLE" -eq 1 ]; then
		printf "  ${GREEN}AVAILABLE${RESET} ./checker\n"
	else
		printf "  ${YELLOW}SKIP${RESET} ./checker NOT FOUND\n"
	fi
}

run_basic_tests()
{
	section "1. BASIC FUNCTIONAL TESTS"

	test_valid "ALREADY SORTED" 1 2 3 4 5
	test_valid "REVERSE ORDER" 5 4 3 2 1
	test_valid "SINGLE NUMBER" 42
	test_valid "NEGATIVE NUMBERS" -5 -1 -10 0 3
	test_valid "MIXED SIGNS" 10 -10 5 -5 0
	test_valid "TWO NUMBERS" 2 1
	test_valid "ALTERNATING ORDER" 1 5 2 4 3
	test_valid "LARGE VALUES" 2147483647 -2147483648 0
}

run_parsing_tests()
{
	section "2. PARSING TESTS"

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
}

generate_cases()
{
	local size
	local sample
	local file

	for size in 10 100 500 1000 2000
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
	local -a args

	subsection "RANDOM FUNCTIONAL — $mode"

	printf "  Samples per size: %d\n" "$RANDOM_RUNS"
	printf "  %-8s | %-10s | %-10s | %-10s | %-10s | %-10s\n" \
		"SIZE" "PASSED/TOTAL" "FAILED" "AVG OPS" "WORST" "AVG TIME"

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

			if validate_success 0; then
				if internal_checker "${args[@]}"; then
					operations=$(operation_count)
					total_ops=$((total_ops + operations))
					passed=$((passed + 1))

					if [ "$operations" -gt "$worst_ops" ]; then
						worst_ops=$operations
					fi
				else
					FD_ERROR="INCORRECT FINAL STACK OR INVALID OPERATIONS"
					failed=$((failed + 1))
					printf "  ${RED}FAILED SAMPLE %d — %s / %s${RESET}\n" \
						"$sample" "$mode" "$size"
					printf "    REASON: %s\n" "$FD_ERROR"
					show_sequence "$numbers"
				fi
			else
				failed=$((failed + 1))
				printf "  ${RED}FAILED SAMPLE %d — %s / %s${RESET}\n" \
					"$sample" "$mode" "$size"
				printf "    REASON: %s\n" "$FD_ERROR"
				show_sequence "$numbers"
			fi
		done

		average_ops=0
		average_time="0.0000"

		if [ "$passed" -gt 0 ]; then
			average_ops=$((total_ops / passed))
		fi

		average_time=$(awk -v ns="$total_time" -v n="$RANDOM_RUNS" \
			'BEGIN { printf "%.4f", ns / n / 1000000000 }')

		printf "  %-8s | %4d / %-5d | %-10d | %-10d | %-10d | %-10s\n" \
			"$size" "$passed" "$RANDOM_RUNS" "$failed" \
			"$average_ops" "$worst_ops" "$average_time"

		TOTAL=$((TOTAL + RANDOM_RUNS))
		ERRORS=$((ERRORS + failed))
	done
}

run_all_random_functional()
{
	local mode
	local found=0

	section "3. RANDOM FUNCTIONAL TESTS"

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
}

performance_samples()
{
	local mode="$1"
	local size="$2"

	case "$mode:$size" in
		--simple:100) printf 12 ;;
		--simple:500) printf 12 ;;
		--simple:1000) printf 3 ;;
		--simple:2000) printf 2 ;;
		--medium:100) printf 12 ;;
		--medium:500) printf 12 ;;
		--medium:1000) printf 8 ;;
		--medium:2000) printf 8 ;;
		--complex:100) printf 12 ;;
		--complex:500) printf 12 ;;
		--complex:1000) printf 8 ;;
		--complex:2000) printf 8 ;;
	esac
}

run_performance_algorithm()
{
	local mode="$1"
	local name="${mode#--}"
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
	local result
	local bench
	local -a args

	bench=0
	if [ "$BENCH_AVAILABLE" -eq 1 ]; then
		bench=1
	fi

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
			"$name" "$size" "$samples"

		while [ "$sample" -lt "$samples" ]
		do
			sample=$((sample + 1))
			numbers=$(sed -n "${sample}p" "$TMP_DIR/cases_$size")
			read -r -a args <<< "$numbers"

			printf "    RUN %02d/%02d...\n" "$sample" "$samples"

			start=$(timestamp)
			SKIP_VG=1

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

			if validate_success "$bench"; then
				if internal_checker "${args[@]}"; then
					operations=$(operation_count)
					total_ops=$((total_ops + operations))
					successful=$((successful + 1))

					if [ "$operations" -gt "$worst_ops" ]; then
						worst_ops=$operations
					fi
				else
					FD_ERROR="INCORRECT FINAL STACK OR INVALID OPERATIONS"
					failed=$((failed + 1))
					printf "    ${RED}FAIL — %s${RESET}\n" "$FD_ERROR"
					show_sequence "$numbers"
				fi
			else
				failed=$((failed + 1))
				printf "    ${RED}FAIL — %s${RESET}\n" "$FD_ERROR"
				show_sequence "$numbers"
			fi

			if [ "$failed" -gt 0 ]; then
				printf "PERFORMANCE / %s / %s / %s: %s\n" \
					"$mode" "$size" "$sample" "$FD_ERROR" \
					>> "$FAILED_TESTS"
			fi

			TOTAL=$((TOTAL + 1))
		done

		average_ops=0
		average_time="0.0000"

		if [ "$successful" -gt 0 ]; then
			average_ops=$((total_ops / successful))
		fi

		average_time=$(awk -v ns="$total_time" -v n="$samples" \
			'BEGIN { printf "%.4f", ns / n / 1000000000 }')

		result="$TMP_DIR/result_${name}_${size}"

		printf "%s|%s|%s|%s|%s\n" \
			"$average_ops" "$worst_ops" "$average_time" \
			"$successful" "$failed" > "$result"

		printf "    AVG OPS: %s | WORST: %s | AVG TIME: %ss | PASS: %s/%s\n" \
			"$average_ops" "$worst_ops" "$average_time" \
			"$successful" "$samples"

		ERRORS=$((ERRORS + failed))
	done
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

	section "5. PERFORMANCE RESULTS"

	printf "  %-10s | %-6s | %-10s | %-10s | %-10s | %-8s\n" \
		"ALGORITHM" "SIZE" "AVG OPS" "WORST" "AVG TIME" "PASSED"

	for mode in "${ALGORITHMS[@]}"
	do
		if [[ " ${SUPPORTED_ALGOS[*]} " != *" $mode "* ]]; then
			continue
		fi

		name="${mode#--}"

		for size in "${PERFORMANCE_SIZES[@]}"
		do
			IFS='|' read -r average worst time successful failed \
				< "$TMP_DIR/result_${name}_${size}"

			printf "  %-10s | %-6s | %-10s | %-10s | %-10s | %s\n" \
				"${name^^}" "$size" "$average" "$worst" \
				"$time" "$successful"
		done
	done
}

check_complexity()
{
	local mode="$1"
	local name="${mode#--}"
	local expected
	local avg_small
	local avg_large
	local exponent
	local result

	case "$mode" in
		--simple) expected=2.0 ;;
		--medium) expected=1.5 ;;
		--complex) expected=1.15 ;;
		*) return ;;
	esac

	IFS='|' read -r avg_small _ _ _ _ \
		< "$TMP_DIR/result_${name}_100"
	IFS='|' read -r avg_large _ _ _ _ \
		< "$TMP_DIR/result_${name}_2000"

	if [ "$avg_small" -le 0 ] || [ "$avg_large" -le 0 ]; then
		printf "  %-10s COMPLEXITY: UNVERIFIED\n" "${name^^}"
		return
	fi

	exponent=$(awk -v a="$avg_small" -v b="$avg_large" \
		'BEGIN { printf "%.2f", log(b/a) / log(20) }')

	result=$(awk -v e="$exponent" -v expected="$expected" \
		'BEGIN {
			if (e <= expected + 0.35) print "PASS";
			else if (e <= expected + 0.65) print "REVIEW";
			else print "FAIL";
		}')

	case "$result" in
		PASS)
			printf "  ${GREEN}%-10s COMPLEXITY: PASS${RESET} — exponent %s\n" \
				"${name^^}" "$exponent"
			;;
		REVIEW)
			printf "  ${YELLOW}%-10s COMPLEXITY: REVIEW${RESET} — exponent %s\n" \
				"${name^^}" "$exponent"
			;;
		FAIL)
			printf "  ${RED}%-10s COMPLEXITY: FAIL${RESET} — exponent %s\n" \
				"${name^^}" "$exponent"
			ERRORS=$((ERRORS + 1))
			TOTAL=$((TOTAL + 1))
			printf "COMPLEXITY / %s: exponent %s\n" "$mode" "$exponent" \
				>> "$FAILED_TESTS"
			;;
	esac
}

run_performance()
{
	local mode

	section "4. PERFORMANCE — NO VALGRIND"

	printf "  Valgrind: DISABLED\n"
	printf "  SIMPLE: 12 / 12 / 3 / 2\n"
	printf "  MEDIUM: 12 / 12 / 8 / 8\n"
	printf "  COMPLEX: 12 / 12 / 8 / 8\n"
	printf "  Sizes: 100, 500, 1000, 2000\n"
	printf "  Total planned runs: 109\n"

	if ! generate_cases; then
		fail "PERFORMANCE CASE GENERATION"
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

	section "6. EMPIRICAL COMPLEXITY"

	for mode in "${ALGORITHMS[@]}"
	do
		if [[ " ${SUPPORTED_ALGOS[*]} " == *" $mode "* ]]; then
			check_complexity "$mode"
		fi
	done

	SKIP_VG=0
}

test_bonus_checker()
{
	local output
	local status

	section "7. BONUS CHECKER"

	if [ "$BONUS_AVAILABLE" -eq 0 ]; then
		skip "./CHECKER NOT FOUND"
		return
	fi

	printf "  Testing already sorted...\n"

	printf '' | ./checker 1 2 3 > "$TMP_DIR/checker_out" \
		2> "$TMP_DIR/checker_err"
	status=$?
	output=$(cat "$TMP_DIR/checker_out")

	if [ "$status" -eq 0 ] && [ "$output" = "OK" ] \
		&& [ ! -s "$TMP_DIR/checker_err" ]; then
		pass "BONUS ALREADY SORTED"
	else
		fail "BONUS ALREADY SORTED"
	fi

	printf 'sa\n' | ./checker 2 1 > "$TMP_DIR/checker_out" \
		2> "$TMP_DIR/checker_err"
	status=$?
	output=$(cat "$TMP_DIR/checker_out")

	if [ "$status" -eq 0 ] && [ "$output" = "OK" ] \
		&& [ ! -s "$TMP_DIR/checker_err" ]; then
		pass "BONUS SA"
	else
		fail "BONUS SA"
	fi

	printf '' | ./checker 2 1 > "$TMP_DIR/checker_out" \
		2> "$TMP_DIR/checker_err"
	status=$?
	output=$(cat "$TMP_DIR/checker_out")

	if [ "$status" -eq 0 ] && [ "$output" = "KO" ]; then
		pass "BONUS UNSORTED"
	else
		fail "BONUS UNSORTED"
	fi
}

run_norminette()
{
	local status

	section "8. NORMINETTE"

	if [ "$NORM_AVAILABLE" -eq 0 ]; then
		skip "NORMINETTE NOT INSTALLED"
		return
	fi

	find . -type f \( -name "*.c" -o -name "*.h" \) \
		-not -path "./.git/*" > "$TMP_DIR/sources"

	if [ ! -s "$TMP_DIR/sources" ]; then
		skip "NO C FILES FOUND"
		return
	fi

	xargs norminette < "$TMP_DIR/sources" > "$TMP_DIR/norm.log" 2>&1
	status=$?

	TOTAL=$((TOTAL + 1))

	if [ "$status" -eq 0 ]; then
		NORM_STATUS="PASS"
		printf "  ${GREEN}PASS${RESET} NORMINETTE\n"
	else
		NORM_STATUS="FAIL"
		ERRORS=$((ERRORS + 1))
		printf "  ${RED}FAIL${RESET} NORMINETTE\n"
		cat "$TMP_DIR/norm.log"
		printf "NORMINETTE: ERRORS FOUND\n" >> "$FAILED_TESTS"
	fi
}

show_valgrind_report()
{
	section "9. VALGRIND REPORT"

	if [ "$VG_AVAILABLE" -eq 0 ]; then
		skip "VALGRIND NOT INSTALLED"
		return
	fi

	printf "  Executions checked: %d\n" "$VG_RUNS"
	printf "  Executions with memory errors: %d\n" "$VG_ERRORS"

	if [ "$VG_ERRORS" -eq 0 ]; then
		printf "  ${GREEN}PASS${RESET}\n"
		return
	fi

	printf "  ${RED}FAIL${RESET}\n"

	while IFS='|' read -r label log
	do
		printf "\n  ${RED}%s${RESET}\n" "$label"
		cat "$log"
		printf "VALGRIND / %s\n" "$label" >> "$FAILED_TESTS"
	done < "$VG_ERROR_LOG"

	ERRORS=$((ERRORS + VG_ERRORS))
}

final_report()
{
	section "10. FINAL REPORT"

	printf "  Total tests:  %d\n" "$TOTAL"
	printf "  Failed tests: %d\n" "$ERRORS"

	if [ "$VG_AVAILABLE" -eq 1 ]; then
		if [ "$VG_ERRORS" -eq 0 ]; then
			printf "  Valgrind: ${GREEN}PASS${RESET}\n"
		else
			printf "  Valgrind: ${RED}FAIL${RESET}\n"
		fi
	else
		printf "  Valgrind: ${YELLOW}SKIP${RESET}\n"
	fi

	if [ "$NORM_STATUS" = "PASS" ]; then
		printf "  Norminette: ${GREEN}PASS${RESET}\n"
	elif [ "$NORM_STATUS" = "FAIL" ]; then
		printf "  Norminette: ${RED}FAIL${RESET}\n"
	else
		printf "  Norminette: ${YELLOW}SKIP${RESET}\n"
	fi

	if [ -s "$FAILED_TESTS" ]; then
		printf "\n${RED}FAILED TEST DETAILS${RESET}\n"
		cat "$FAILED_TESTS"
	else
		printf "\n${GREEN}ALL TESTS PASSED${RESET}\n"
	fi
}

detect_features
run_basic_tests
run_parsing_tests

if generate_cases; then
	run_all_random_functional
else
	fail "RANDOM CASE GENERATION"
fi

run_performance
test_bonus_checker
run_norminette
show_valgrind_report
final_report

if [ "$ERRORS" -gt 0 ]; then
	exit 1
fi

exit 0

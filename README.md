*This project has been created as part of the 42 curriculum by tisilva, leomiran.*

# push_swap

Sort a sequence of integers with two stacks and eleven instructions, using as few operations as possible.

## Description

**push_swap** is an algorithmic project from the 42 curriculum. The program reads a list of unique integers, places them in **Stack A**, and prints to standard output a sequence of instructions that leaves Stack A sorted in ascending order (smallest value on top). **Stack B** starts empty and serves as auxiliary storage.

The project focuses on algorithm design, complexity analysis, stack manipulation and optimisation. It also explores how the *initial disorder* of a sequence can guide the choice of sorting strategy: the default `--adaptive` mode measures the disorder first and then picks the strategy that suits it.

## Table of Contents

- [Project Overview](#project-overview)
- [Stack Operations](#stack-operations)
- [Disorder Metric](#disorder-metric)
- [Sorting Strategies](#sorting-strategies)
- [Benchmark Mode](#benchmark-mode)
- [Instructions](#instructions)
- [Usage](#usage)
- [Input Validation](#input-validation)
- [Testing](#testing)
- [Performance Targets](#performance-targets)
- [Code Organisation](#code-organisation)
- [Resources](#resources)
- [AI Usage](#ai-usage)

## Project Overview

- **Stack A** initially contains all input integers and must end sorted in ascending order. The **first** input integer is the **top** of Stack A.
- **Stack B** starts empty.

| Option | Strategy | Operation complexity |
|---|---|---:|
| `--simple` | Simple | O(n²) |
| `--medium` | Medium | O(n√n) |
| `--complex` | Complex | O(n log n) |
| `--adaptive` | Chosen from the initial disorder | Depends on disorder |

`--adaptive` is the default when no strategy option is given.

The complexity classes refer to the **number of push_swap operations generated**, not to the running time of conventional array-based sorting algorithms.

## Stack Operations

Every strategy is built from the following instructions. An operation on a stack with fewer than two elements (or a push from an empty stack) does nothing.

| Instruction | Description |
|---|---|
| `sa` | Swap the first two elements of Stack A. |
| `sb` | Swap the first two elements of Stack B. |
| `ss` | Execute `sa` and `sb` simultaneously. |
| `pa` | Push the top element of B onto A. |
| `pb` | Push the top element of A onto B. |
| `ra` | Rotate A upwards: the first element becomes the last. |
| `rb` | Rotate B upwards: the first element becomes the last. |
| `rr` | Execute `ra` and `rb` simultaneously. |
| `rra` | Reverse rotate A: the last element becomes the first. |
| `rrb` | Reverse rotate B: the last element becomes the first. |
| `rrr` | Execute `rra` and `rrb` simultaneously. |

Both stacks are implemented as singly linked lists; each operation only relinks nodes and never copies values.

## Disorder Metric

Before any operation, the program measures how far Stack A is from being sorted. It counts the **inversions**: every pair of elements in which a larger value appears before a smaller one counts as one mistake.

$$
\text{Disorder} = \frac{\text{Inversions}}{\text{Total Pairs}}
\qquad\text{where}\qquad
\text{Total Pairs} = \frac{n(n-1)}{2}
$$

The result ranges from `0` to `1`:

- `0.00`: the stack is already sorted.
- `1.00`: the stack is in reverse order.
- Anything in between: partially ordered input.

For fewer than two elements the disorder is `0`.

| Stack A (top first) | Inversions | Pairs | Disorder |
|---|---:|---:|---:|
| `1 2 3` | 0 | 3 | 0.00 |
| `3 1 2` | 2 (`3>1`, `3>2`) | 3 | 0.67 |
| `3 2 1` | 3 | 3 | 1.00 |

## Sorting Strategies

For each strategy this section states the technique used, why it suits its role, and the upper-bound reasoning for the operation count and for the auxiliary space.

### Simple — O(n²)

**Technique: minimum extraction (selection sort on stacks).**

1. Find the position of the **minimum** of Stack A.
2. Bring it to the top by the shorter path: `ra` if it is in the upper half of A, `rra` otherwise.
3. If A is still not sorted, `pb` it to Stack B. B therefore receives the values in ascending order, with the largest one on top.
4. Repeat until the rest of A is already sorted. A is checked before every extraction, so the loop stops as soon as the remaining elements are in order, and no work is wasted on them.
5. `pa` everything back. B holds the extracted values with the largest on top. Each `pa` puts a smaller value on A than the one before, so A ends up sorted with the smallest value on top.

**Why it suits low disorder (`disorder < 0.2`).** When the input is almost sorted, the minimum is usually at the top of A or very close to it. It often takes zero or a few rotations to reach. The early-stop check also matters: once the remaining part of A is in order, nothing else is pushed. On such inputs the real cost is far below the quadratic worst case. The strategy also needs no preprocessing and no extra memory.

**Upper-bound reasoning.** At most `n` minimums are extracted. Finding one is a scan of A, which costs time but generates no operations. Bringing it to the top takes at most `⌊size/2⌋` rotations, because the shorter direction is always chosen. Each extraction then costs one `pb`, and each element later costs one `pa`:

$$
\sum_{k=1}^{n} \frac{k}{2} + n + n \;\approx\; \frac{n^2}{4} + 2n
$$

Total: **O(n²)** operations. For comparison, the worst count we measured on random permutations of 500 numbers was about 33,000. This is why the strategy is kept for low-disorder inputs.

**Auxiliary space.** O(1) beyond the two stacks: only a few counters. Stack B holds at most `n` nodes.

### Medium — O(n√n)

**Technique: chunk-based partition on normalised indices.**

1. Work on the **ranks** (`index`) produced by normalisation, so the values are exactly `0 … n−1`. No extra array is needed to know which chunk a value belongs to.
2. **Chunk size.** Compute `c`, the smallest integer such that `c > (n − 1) / c` (about `√n`), and use chunks of `2c` values: 20 values per chunk for 100 numbers (5 chunks), 46 for 500 (11 chunks).
3. Process the chunks **from the largest values to the smallest**. For the current chunk `[low, high)`:
   - **Push phase:** go through Stack A exactly once, one step per element. If the top element's index belongs to the chunk, `pb`; otherwise `ra`. After a full pass, the elements left in A are back in their original cyclic order.
   - **Restore phase:** while B is not empty, find the **maximum** of B, bring it to the top by the shorter of `rb` / `rrb`, and `pa`. The chunk returns to A sorted, with its smallest value on top.
4. Each restored chunk lands on top of the larger chunks restored before it. After the last chunk, which holds the smallest values, Stack A is fully sorted.

Inputs that are already sorted produce no operations.

**Why it suits medium disorder (`0.2 ≤ disorder < 0.5`).** The strategy does not rely on long sorted runs, so its cost stays bounded when the input is only partly ordered. It is also much cheaper than the quadratic strategy on larger sequences. Its cost depends mainly on the size of the input, not on how disordered it is.

**Upper-bound reasoning.** Let `s = 2c ≈ 2√n` be the chunk size and `k = ⌈n / s⌉ ≈ √n / 2` the number of chunks.

- *Push phase.* Every earlier chunk has already been restored, so A always holds `n` elements at the start of a pass. Each pass costs exactly `n` operations (`ra` or `pb`). Over `k` chunks: `k · n ≈ n√n / 2`.
- *Restore phase.* A chunk puts at most `s` elements in B. Each maximum is at most `s / 2` positions from the top or the bottom, so restoring one chunk costs at most `s · s/2` rotations plus `s` pushes. Over `k` chunks: `k · s²/2 + n = n · s/2 + n ≈ n√n + n`.

$$
\text{Operations} \;\lesssim\; \tfrac{1}{2}n\sqrt{n} + n\sqrt{n} + n \;=\; O(n\sqrt{n})
$$

Total: **O(n√n)** operations. Measured worst cases on random permutations: about 900 operations for 100 numbers and about 9,000 for 500.

**Auxiliary space.** O(1) beyond the two stacks: the ranks are stored in each node's `index` field, and the algorithm only keeps a few counters. Stack B holds at most one chunk, about `2√n` nodes.

### Complex — O(n log n)

**Technique: LSD binary radix sort on normalised indices.**

1. **Normalisation.** Before sorting, every value is replaced by its **rank** (`index`): the number of values smaller than it. The indices are therefore exactly `0 … n−1`, whatever the original values were (negative numbers, gaps, `INT_MIN`/`INT_MAX`). This gives the radix sort a compact range with no negative numbers.
2. Compute the number of rounds: the number of bits needed to write `n − 1` (7 rounds for 100 numbers, 9 for 500).
3. **For each bit, from the least significant to the most significant:**
   - go through all `n` elements of A exactly once: if the current bit of the top element's index is `1`, `ra` (it stays in A); if it is `0`, `pb` (it goes to B);
   - `pa` everything back from B.
4. After the last round, A is sorted.

**Why it works.** Each round is a *stable* partition on one bit. Values with bit `0` end up on top, values with bit `1` below them, and inside each group the relative order from the previous round is kept. After processing bits `0 … k`, the stack is sorted by the lowest `k+1` bits. After the last bit, it is fully sorted.

**Why it suits high disorder (`disorder ≥ 0.5`).** Radix sort does not compare elements and does not benefit from existing order. Its cost is the same whether the input is nearly sorted or completely shuffled. That is a disadvantage for low disorder, but on highly disordered inputs it is an advantage: the number of operations is predictable and grows only as `n log n`. The quadratic and `n√n` strategies get worse quickly in that range.

**Upper-bound reasoning.** With `b = ⌈log₂ n⌉` rounds:

- in each round, every element costs exactly one operation (`ra` or `pb`): `n` operations;
- every element that went to B costs one `pa`: at most `n` operations.

$$
\text{Operations} \le b \cdot 2n = 2n\lceil \log_2 n \rceil
$$

Total: **O(n log n)** operations. The bound is exact, not an estimate: no round can do more than `2n` operations. Measured worst cases: about 1,084 operations for 100 numbers and about 6,784 for 500.

**Auxiliary space.** O(1) beyond the two stacks. The ranks are stored in the `index` field each node already has, and normalisation uses no temporary array. Stack B holds at most `n` nodes.

### Adaptive

Measures the initial disorder and selects the strategy accordingly:

| Disorder | Selected strategy | Required complexity |
|---|---|---|
| `disorder < 0.2` | Simple | O(n²) |
| `0.2 ≤ disorder < 0.5` | Medium | O(n√n) |
| `disorder ≥ 0.5` | Complex | O(n log n) |

These thresholds follow the project specification.

## Benchmark Mode

The optional `--bench` flag enables benchmark reporting. After sorting, the program writes the following to **standard error**:

- the initial disorder, as a percentage with two decimal places;
- the selected strategy and its complexity class;
- the total number of operations;
- the count of every operation type: `sa`, `sb`, `ss`, `pa`, `pb`, `ra`, `rb`, `rr`, `rra`, `rrb`, `rrr`.

The operation sequence goes to **standard output** and the benchmark data to **standard error**, so the two never interfere:

```bash
./push_swap --bench 4 67 3 87 23 > operations.txt   # benchmark appears on the terminal
./push_swap --bench 4 67 3 87 23 2> bench.txt       # operations appear on the terminal
```

`--bench` can be combined with any strategy option. Used on its own, it runs the adaptive strategy.

## Instructions

### Requirements

- A C compiler.
- `make`.
- The 42 `checker` program, or an equivalent checker, to validate the output.

### Compilation

```bash
git clone https://github.com/leonardomirandalx-code/push_swap.git
cd push_swap
make
```

This produces the `push_swap` executable.

### Makefile Rules

| Command | Description |
|---|---|
| `make` / `make all` | Compile the project. |
| `make clean` | Remove object files. |
| `make fclean` | Remove object files and the executable. |
| `make re` | Clean and recompile. |

Running `make` again without changing any source file does not relink.

## Usage

```text
./push_swap [strategy] [--bench] integer [integer ...]
```

Options can be placed **anywhere** on the command line; these commands are equivalent:

```bash
./push_swap --medium --bench 4 67 3 87 23
./push_swap 4 67 --bench 3 87 --medium 23
./push_swap 4 67 3 87 23 --medium --bench
./push_swap "4 67 --medium 3" 87 23 --bench
./push_swap "--medium --bench 4 67 3 87 23"
```

### Choose a strategy

```bash
./push_swap 4 67 3 87 23                  # adaptive (default)
./push_swap --simple 5 4 3 2 1
./push_swap --medium 4 67 3 87 23
./push_swap --complex 4 67 3 87 23
./push_swap --adaptive 4 67 3 87 23
```

### Benchmark

```bash
./push_swap --adaptive --bench 4 67 3 87 23
```

### Verify the output

```bash
ARG="4 67 3 87 23"
./push_swap $ARG | ./checker_linux $ARG     # prints OK when correctly sorted
```

### Count the operations

```bash
ARG="4 67 3 87 23"
./push_swap $ARG | wc -l
```

## Input Validation

The program accepts a sequence of **unique** integers, given as separate arguments, as one quoted argument, or as a mix of both. At least one integer is required.

Each integer has the form *optional sign followed by one or more decimal digits*, and must fit in a signed 32-bit integer:

$$
-2147483648 \le n \le 2147483647
$$

Options (`--simple`, `--medium`, `--complex`, `--adaptive`, `--bench`) are optional. They can appear **in any position** on the command line (before, between or after the integers), either as separate arguments or **inside a quoted argument** together with the integers. Each option may be given **at most once** (counting every argument and every quoted string), and only one strategy option is allowed.

### Valid inputs

| Case | Example | Notes |
|---|---|---|
| Positive integers | `./push_swap 1 2 3 4 5` | |
| Negative integers | `./push_swap -1 -2 -3` | |
| Mixed signs and zero | `./push_swap -10 42 0 7 -3` | |
| Single integer | `./push_swap 42` | Valid; no operations are needed. |
| Integer limits | `./push_swap -2147483648 2147483647` | Both boundaries are valid. |
| One quoted argument | `./push_swap "4 67 3 87 23"` | |
| Several spaces | `./push_swap "  4    67   3  87   23  "` | |
| Leading zeros | `./push_swap 0042 0007 0001` | The numeric value is what counts. |
| Explicit `+` sign | `./push_swap +42 +7 +1` | |
| Tab-separated | `./push_swap $'4\t67\t3\t87\t23'` | See the separators below. |
| Options in any position | `./push_swap 4 67 --medium 3 87 23`, `./push_swap 4 67 3 87 23 --bench` | The position of an option does not matter. |
| Options inside a quoted argument | `./push_swap "4 67 --medium 3 87 23"`, `./push_swap "--bench 4 67" 3 87 23` | Options are recognised inside a quoted string too. |

**Recognised separators** inside a quoted argument: space, `\t`, `\n`, `\v`, `\f` and `\r`.

### Invalid inputs

Every invalid input prints `Error` to **standard error** and produces no instructions.

| Case | Example | Why |
|---|---|---|
| Duplicates | `./push_swap 1 2 2 3` | Repeated value. |
| Duplicates written differently | `./push_swap 01 1`, `+42 42`, `-0 0` | Duplicates are detected by numeric value, not by text. |
| Non-numeric text | `./push_swap 1 2 abc`, `1a 2 3` | |
| Incomplete sign | `./push_swap +`, `-`, `1 + 2` | A sign must be followed by a digit. |
| Repeated signs | `./push_swap ++42`, `--42`, `+-42`, `-+42` | Only one sign is allowed. |
| Decimals | `./push_swap 1.5 2 3`, `3,5 4` | Only integers are accepted. |
| Above `INT_MAX` | `./push_swap 2147483648`, `999999999999` | Out of range. |
| Below `INT_MIN` | `./push_swap -2147483649` | Out of range. |
| Empty argument | `./push_swap ""` | |
| Only whitespace | `./push_swap "     "` | |
| Wrong separators | `./push_swap "1,2,3"`, `"1;2;3"` | Only whitespace separates numbers. |
| Unknown option | `./push_swap --unknown 1 2 3` | |
| Conflicting strategies | `./push_swap --simple --complex 1 2 3` | One strategy per run. |
| Repeated option | `./push_swap --simple --simple 1 2 3`, `./push_swap --bench --bench 1 2 3`, `./push_swap --simple "--simple 1 2 3"` | Each option may appear only once, even if repeated identically, across separate arguments or inside a quoted argument. |
| No integers | `./push_swap --simple`, `--bench`, `--adaptive --bench` | Options do not replace the integer sequence. |

### Special cases

| Case | Example | Behaviour |
|---|---|---|
| No arguments | `./push_swap` | No output at all. |
| Already sorted | `./push_swap 1 2 3 4 5` | No operations. |

## Testing

### Sizes and arrangements

```bash
./push_swap 2 1
./push_swap 1 2 3 4 5
./push_swap 5 4 3 2 1
./push_swap -10 42 0 7 -3
```

### Limits, duplicates and parsing

```bash
./push_swap -2147483648 2147483647
./push_swap 2147483648            # Error
./push_swap -2147483649           # Error
./push_swap 1 2 2 3               # Error
./push_swap --simple --simple 1 2 3   # Error (repeated option)
./push_swap --simple --complex 1 2 3  # Error (conflicting strategies)
./push_swap 4 67 --medium 3 87 23     # option in the middle: valid
./push_swap "4 67 --medium 3 87 23"   # option inside a quoted argument: valid
./push_swap --simple "--simple 1 2 3" # Error (repeated option across arguments)
./push_swap 01 1                  # Error
./push_swap -0 0                  # Error
./push_swap "4 67 3 87 23"
./push_swap "  4    67   3  87   23  "
./push_swap $'4\t67\t3\t87\t23'
```

Check that errors go to standard error and not to standard output:

```bash
./push_swap 1 1 2>&1 >/dev/null   # prints "Error" (stderr only)
```

### Random permutations

Validate 100 random permutations of 100 numbers (the expected result is `100 OK`):

```bash
for i in $(seq 1 100); do
	ARG=$(shuf -i 0-9999 -n 100 | tr '\n' ' ')
	./push_swap $ARG | ./checker_linux $ARG
done | sort | uniq -c
```

Find the worst operation count over 100 permutations of 500 numbers:

```bash
for i in $(seq 1 100); do
	ARG=$(shuf -i 0-9999 -n 500 | tr '\n' ' ')
	./push_swap $ARG | wc -l
done | sort -n | tail -1
```

Compare the strategies on the same input by adding `--simple`, `--medium` or `--complex` to the commands above.

## Performance Targets

Operation-count targets from the project specification:

| Input size | Minimum requirement | Good performance | Excellent performance |
|---|---:|---:|---:|
| 100 numbers | Below 2,000 | Below 1,500 | Below 700 |
| 500 numbers | Below 12,000 | Below 8,000 | Below 5,500 |

## Code Organisation

| Location | Responsibility |
|---|---|
| `main.c` | Program entry point. |
| `push_swap.h` | Types, enums and function prototypes. |
| `parsing/` | Argument parsing and validation: numbers, options, range, duplicates. |
| `helpers/` | Whitespace-aware `split`, `atoi` with range check, string utilities, and the linked-list stack helpers. |
| `actions/` | The eleven stack operations, individual and combined. |
| `Makefile` | `all`, `clean`, `fclean`, `re`. |

## Resources

- [42 School](https://42.fr/)
- [C Reference — cppreference](https://en.cppreference.com/w/c.html)
- [Linux Manual Pages](https://man7.org/linux/man-pages/)
- [GNU Make Manual](https://www.gnu.org/software/make/manual/)
- [AI](#ai-usage)

## AI Usage

- exploring algorithmic approaches and reviewing its operation-count bound;
- reviewing the input parser;
- writing test scripts;
- debugging;

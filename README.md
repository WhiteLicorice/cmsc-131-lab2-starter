<!--no-pdf-->
# CMSC 131 Lab 2 Starter

[![lab2-checks](https://github.com/WhiteLicorice/cmsc-131-lab2-starter/actions/workflows/test.yml/badge.svg)](https://github.com/WhiteLicorice/cmsc-131-lab2-starter/actions/workflows/test.yml)

A C-callable library of sort, search, and utility routines in assembly. The manual is the assignment. This file is the repository's own notes.

## Layout

```text
Makefile       platform preamble and build rules
bench.c        provided: file I/O, timing, the C-side comparison, the hostile caller
cdecl.h        provided: the calling-convention macros
LICENSE        provided
sort.asm       yours
search.asm     yours
util.asm       yours
run_tests.sh   provided: the correctness gate
tests/         provided: the test corpus
```

## What to Run

On Windows, run these commands in Git Bash, the shell from Block 1. In that
shell, `make` is your alias for `mingw32-make`. On Linux, use your terminal.

```bash
make
make check
```

`make` builds `bench`. `make check` builds, then runs `./run_tests.sh`,
which reports each check and exits nonzero when any of them fail. Each run
is captured first. Its exit status is read before its text is examined,
so a program that prints the right line and then crashes still fails.

## Reading a First Run

The assembly files ship as stubs that assemble and link as-is, so the build
works before you write any code. Right now they do nothing useful, and 19
of the 36 checks fail. The seventeen that pass prove little. Four are files
that arrive empty, single-element, or already sorted. `gcd(0, 0)` expects 0.
The hostile caller cannot be upset by a stub that touches no register. The
rest are argument and file refusals that the harness performs before any
assembly runs. That red run is the correct starting state for a starter. The
badge stays red until you implement the routines.

The provided files are fixtures. The grader compares your fork against the
starter. An edit to `bench.c`, `Makefile`, `run_tests.sh`, or a `tests/`
file appears as a diff in the open.

## Documentation

The three sections at the end of this file are yours. Complete Design Notes
and Subsystem Ownership before the Week 1 progress report. Complete Quirks
and Issues before the Week 3 progress report. Each section says what it
needs. Leave the rest of this file as it is.

---

## Design Notes

Complete this section before the Week 1 progress report and finish it by
Week 3. The syllabus asks for problem analysis, a solution architecture,
and an estimated timeline. The manual's Deliverables section lists what
this activity adds. Keep each part short. Update it when the plan changes.

### Problem analysis

The four routines `bench.c` expects and what each one returns. Which
registers you preserve and why.

**The four routines.** `bench.c` declares these and calls each one under
cdecl.

| Routine | Arguments | Returns |
|---|---|---|
| `qsort_asm` | `int *arr, int n` | nothing. It sorts `arr` in place. |
| `bsearch_asm` | `int *arr, int n, int key` | the index of `key`, or -1 if `key` is absent |
| `gcd_asm` | `int a, int b` | the greatest common divisor |
| `sum_range_asm` | `int lo, int hi` | the sum of the integers from `lo` to `hi` |

`gcd_asm` also sets the global `gcd_depth` to the deepest level its
recursion reached. `sum_range_asm` calls the C function `bench_callback`
once per call from C.

**Passing arguments.** The caller pushes the arguments onto the stack from
right to left, so the first argument is pushed last and sits nearest the
top. `call` then pushes the return address. After the prologue, the first
argument is at `[ebp+8]`, the second at `[ebp+12]`, and the third at
`[ebp+16]`. When the routine returns, the caller removes the arguments by
adding 4 bytes per argument to `esp`. The routine itself only runs `ret`.
Our routines follow the same rule for every call they make, including each
recursive call.

**Registers.** Every routine obeys cdecl, because C calls it. C code keeps
values in `ebx`, `esi`, `edi`, and `ebp` across a call and expects them
back unchanged. A routine can change `eax`, `ecx`, and `edx` freely. The
result goes in `eax`. The caller removes the arguments after the call.

- `enter` and `leave` save and restore `ebp` in every routine.
- A routine that changes `ebx`, `esi`, or `edi` pushes it at entry and
  pops it before `leave`.
- `pusha` and `popa` are safe only in a routine that returns nothing,
  such as `qsort_asm`. `popa` also restores `eax`, and that erases a
  result.
- `sum_range_asm` uses only `eax`, so it saves no other register. It
  calls `bench_callback`. That function is C, so it can change `eax`,
  `ecx`, and `edx`. `sum_range_asm` keeps no value in those registers
  across the call.

`bench --hostile` checks these rules. It puts a marker value in `ebx`,
`esi`, and `edi`, calls each routine, and fails if a marker changed or if
`esp` moved.

### Solution architecture

A stack frame diagram for one recursive call of `qsort_asm`, showing where
the arguments, the return address, saved `ebp`, and the saved registers
sit. Why `sum_range_asm` is reentrant.

**Frame of one `qsort_inner` call.** `qsort_asm` is the cdecl entry point
that C calls. The recursion happens in `qsort_inner`, so one recursive
call of `qsort_asm` is one call of `qsort_inner`. The caller pushes `hi`,
then `lo`, then `arr`, and executes `call`. `enter 4,0` then pushes `ebp`
and reserves four bytes for the local `p`. The stack grows downward, so
the diagram puts the higher addresses at the top.

```text
 higher addresses
 +--------------------+
 | hi                 |  [ebp+16]  pushed first by the caller
 | lo                 |  [ebp+12]
 | arr                |  [ebp+8]   pushed last by the caller
 | return address     |  [ebp+4]   pushed by call
 | saved ebp          |  [ebp]     pushed by enter, ebp points here
 | p                  |  [ebp-4]   local, reserved by enter 4,0
 +--------------------+  <- esp
 lower addresses
```

The frame takes 24 bytes: three arguments, the return address, the saved
`ebp`, and `p`. `p` is the index that `partition` returns. The routine
keeps it at `[ebp-4]` because the first recursive call may change every
caller-saved register, and the second call needs `p + 1`.

**Where the saved registers sit.** `qsort_inner` saves no register, since
it never changes `ebx`, `esi`, or `edi`. `qsort_asm` runs `pusha` once, in
its own frame, before the first call of `qsort_inner`. `partition` saves
`ebx`, `esi`, and `edi` in its own frame, which sits below the frame above
while `partition` runs and is gone before the recursion starts. Each
recursive call pushes another frame of this shape below the current one.
The depth is about log n on good input and n on sorted input.

**Why `sum_range_asm` is reentrant.** A reentrant routine stays correct
when a second call starts before the first call ends.
`bench --reentrancy` causes this. `sum_range_asm(1, 1000)` calls
`bench_callback`, and the callback calls `sum_range_asm(1, 100)` before
the first call continues.

`sum_range_asm` keeps all of its state on the stack and in `eax`. It uses
no `.data` or `.bss` storage. Each recursive call of `sum_range_rec` gets
its own frame, and that frame holds its own copy of `lo` at `[ebp+8]`.
After the recursive call returns, the routine adds the `lo` from its own
frame. The nested call puts its frames below the frames of the first call
and removes them before it returns. Thus the nested call cannot change a
value that the first call reads later.

**What a non-reentrant version looks like.** Keep a running total in one
`.bss` variable. The entry point sets `total` to 0, calls `bench_callback`,
and starts the recursion. Each level adds its `lo` to `total`, and the
entry point returns `total` at the end. This is still recursive, and it
gives the right answer when nothing overlaps.

It goes wrong in `bench --reentrancy`. The outer call sets `total` to 0
and calls the callback. The callback runs a complete nested call, which
sets `total` to 0 again, adds 1 to 100, and leaves 5050 in `total`. The
nested call returns 5050, which is correct. The outer call then continues
and adds 1 to 1000 on top of the 5050 that is still there. It returns
505550 instead of 500500. We built this version separately and ran it to
confirm those numbers. Both calls write the same variable, so the second
call corrupts the first.

**Why the sort and the search are recursive.** Both algorithms solve a
problem on a range by solving the same problem on a smaller range.
Quicksort partitions `lo..hi`, then sorts `lo..p-1` and `p+1..hi`.
Binary search checks the middle, then searches one half. A recursive call
says that directly, and the call stack does the bookkeeping. Each call's
frame holds its own `lo` and `hi`, and `qsort_inner` keeps `p` at
`[ebp-4]`, so after the first recursive call returns, the second one still
knows where its range starts. An iterative quicksort would need its own
array of pending ranges, with its own size limit, to do what the call
stack already does.

Recursion also makes every level a real cdecl call. Each one pushes its
arguments, builds a frame, keeps `ebx`, `esi`, and `edi`, and has its
arguments removed afterwards. A mistake in any of those steps happens at
every level and adds up, so it shows up as a wrong result, a crash, or a
failure in `bench --hostile` instead of hiding. The binary search makes
one call per level, so a loop would do the same work. As a recursion it
also passes the index back up through `eax` at every level, and that
value has to survive each return. The search goes about 10 calls deep on
1,000 values. The sort goes about 10 deep on random input and 1,000 deep
on sorted input.

**Why three assembly files rather than one.** Each file is a separate
module with a clear boundary, the same way a C program is split into
several `.c` files. The `Makefile` assembles `sort.asm`, `search.asm`, and
`util.asm` separately and links them with `bench.o`. NASM assembles each
file on its own, so a file sees only its own labels. Each one marks its
C-facing routines `global`, and `util.asm` declares `bench_callback`
`extern` because the C side defines it. Helpers such as `partition`,
`qsort_inner`, and `sum_range_rec` are not `global`, so the other files
and C cannot call them, and two files cannot clash on a name. A change to
one file only needs that file reassembled, and members can work on the
sort and the search at the same time without touching each other's code.

### Measurements

The ratio `bench` reports on `random1000.txt`, `sorted1000.txt`,
`reverse1000.txt`, `duplicates.txt`, and `identical.txt`. Your worst case
and its cause. One improvement and its estimated effect.

| File | Ratio |
|---|---|
| `random1000.txt` | |
| `sorted1000.txt` | |
| `reverse1000.txt` | |
| `duplicates.txt` | |
| `identical.txt` | |

### Timeline

One line per week. Name the subsystem each week finishes and the member
who owns it.

| Week | Goal | Owner |
|---|---|---|
| 1 | Interface and plan: the four routines, cdecl, the subsystem split | EJ Tolentino |
| 2 | Sorting | John Benedict Aparicio |
| 2 | Binary Search | Julian Hanns T. Medalla |
| 3 | Convention and measurement | EJ Tolentino |
| 4 | Defense | |

## Subsystem Ownership

Complete this section before the Week 1 progress report. The manual lists
the three subsystems. Each member owns one. In a group of four, two members
share one. The commit history must agree with this table.

| Subsystem | Owner |
|---|---|
| Sorting (`qsort_asm` and its partition) | John Benedict Aparicio |
| Searching (`bsearch_asm`, `gcd_asm`) | Julian Hanns T. Medalla |
| Convention and measurement (`sum_range_asm`, the benchmarks) | EJ Tolentino |

## Quirks and Issues

Complete this section before the Week 3 progress report. The syllabus asks
for documentation of quirks and issues with the complete implementation.
One entry per item. State what happens, what causes it, and what the group
did about it.

### Known issues

- **`sum_range_asm` crashes on a range of more than about 130,000
  numbers.** `sum_range_asm(1, 130000)` returns, but
  `sum_range_asm(1, 131000)` stops the program with a stack overflow.
  Each recursive call of `sum_range_rec` puts a 16-byte frame on the
  stack: two arguments, the return address, and the saved `ebp`. The
  Windows build reserves 2 MiB of stack, which holds about 131,000 of
  these frames. We kept the recursion because the manual requires it.
  `bench` uses ranges of only 1,000 and 100 numbers.

### Quirks

- 

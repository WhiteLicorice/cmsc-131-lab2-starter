;
; util.asm - gcd_asm and sum_range_asm, both recursive, callable from C.
;
; This is your starting point: it assembles and links as-is, so the build
; works before you write any code. Right now gcd_asm returns 0, so the
; benchmark's --gcd demo fails. sum_range_asm is done.
;
; The contracts, from bench.c:
;
;       int b                       [ebp+12]
;       int a                       [ebp+8]
;       int gcd_asm(int a, int b)   returns the greatest common divisor
;
;       int hi                      [ebp+12]
;       int lo                      [ebp+8]
;       int sum_range_asm(lo, hi)   returns the sum of lo..hi inclusive
;
; Both are C-facing and must obey cdecl: prologue, args at [ebp+8]+, return
; in eax, preserve ebx/esi/edi/ebp, clean arguments after every call.
;
; gcd_asm also sets the global `gcd_depth` to the recursion depth of its
; most recent call. The depth is the number of gcd calls on the stack at
; the deepest point, the first call counted as 1. gcd(1071, 462) makes
; four calls, so it reaches 4. bench.c declares the global extern and
; prints it after --gcd:
;
;       int gcd_depth               (in .bss, exported, one int)
;
; The manual's requirements:
;
;   * Both recursive (Euclid's algorithm for gcd).
;   * sum_range_asm must be reentrant. It has to stay correct when a second
;     call begins before the first has finished. That means no .data or
;     .bss storage that changes during execution. Everything lives on the
;     stack and in registers. The static gcd_depth global is gcd's, not
;     sum_range's, and it is diagnostic rather than part of a result.
;   * sum_range_asm calls the C function bench_callback(void) once each
;     time C calls it, which is how bench makes one call overlap another.
;     The recursive calls must not call it again. bench counts the calls.
;     Declare it extern and call it with cdecl. It is not in the manual's
;     pseudocode, but it is what the reentrancy demo runs on.
;   * No calls into the C standard library.
;
; Euclid:
;
;   gcd(a, b):
;       if b == 0: return a
;       return gcd(b, a % b)
;
; sum_range, written so that nothing lives outside the stack:
;
;   sum_range(lo, hi):
;       if lo > hi: return 0
;       return lo + sum_range(lo + 1, hi)
;

; Windows C puts a leading underscore on every exported name. Linux C does
; not. The Makefile passes -d ELF_TYPE on Linux. This block then respells
; the names below to match. asm_io.inc does the same for _asm_main in the
; bootcamp blocks. Leave this block alone.
%ifdef ELF_TYPE
  %define _gcd_asm gcd_asm
  %define _sum_range_asm sum_range_asm
  %define _gcd_depth gcd_depth
  %define _bench_callback bench_callback
  section .note.GNU-stack noalloc noexec nowrite progbits
%endif

segment .bss
        global  _gcd_depth
        _gcd_depth      resd    1
        temp            resd    1

segment .text
        global  _gcd_asm
        extern  _bench_callback
_gcd_asm:
        enter   0,0
        pusha

        ;
        ; TODO: gcd. Count the calls. Reset gcd_depth at entry, then keep
        ; the deepest level reached, with the first call as level 1. Carry
        ; the current level in a register or count it in the global, but
        ; leave the peak behind. bench.c reads gcd_depth after the call
        ; returns, so a counter that returns to zero on exit prints 0.
        ;

        cmp     [_gcd_depth], 0
        jnz     .start
        mov     [_gcd_depth], 1

.start:
        add     [_gcd_depth], 1

        mov     ebx, [ebp + 8]  ; value of a
        mov     ecx, [ebp + 12] ; value of b

        ; 0 checks to prevent division by 0
        cmp     ebx, 0
        je      .a_has_zero

        cmp     ecx, 0
        je      .b_has_zero

        ; check for a > b to start Euclid's algorithm for GCD
        cmp     ebx, ecx        
        jg      .a_greater
        jl      .b_greater

        ; fallback case for equal numbers
        mov     eax, ebx
        jmp     .return

.a_greater:
        ; prep the registers for division
        xor     edx, edx        
        mov     eax, ebx   

        div     ecx

        ; store the divisor to eax
        mov     eax, ecx

        ; if remainder is 0 return otherwise recurse
        cmp     edx, 0
        jz      .return
        jmp     .recurse

.b_greater:
        ; prep the registers for division
        xor     edx, edx        
        mov     eax, ecx

        div     ebx

        ; store divisor to eax
        mov     eax, ebx

        ; check if remainder is 0
        cmp     edx, 0
        jz      .return
        jmp     .recurse

.recurse:
        ; push the next values for recursion
        push    eax     ; the quotient    
        push    edx     ; the remainder

        call    _gcd_asm

        add     esp, 8

        jmp     .return

.a_has_zero:
        mov     eax, ecx
        jmp     .return

.b_has_zero:
        mov     eax, ebx

.return:
        mov     [temp], eax
        popa
        mov     eax, [temp]
        leave
        ret

;
; sum_range_asm(lo, hi) - the C entry point. It calls bench_callback once,
; then lets sum_range_rec do the recursion. The callback can start a second
; sum_range_asm before this one returns. That is safe because this routine
; and sum_range_rec keep all their state in their own stack frames.
;
; It uses only eax, so ebx, esi, and edi need no save. bench_callback is C,
; and cdecl lets it change eax, ecx, and edx. Nothing is kept in those
; registers across the call.
;
        global  _sum_range_asm
_sum_range_asm:
        enter   0,0

        call    _bench_callback         ; once per call from C, never again

        push    dword [ebp+12]          ; hi
        push    dword [ebp+8]           ; lo
        call    sum_range_rec           ; eax = lo + ... + hi
        add     esp, 8                  ; the caller removes the arguments

        leave
        ret

;
; sum_range_rec(lo, hi) - the recursion. It is not exported and it does
; not call bench_callback.
;
;       if lo > hi: return 0
;       return lo + sum_range_rec(lo + 1, hi)
;
; Each frame holds its own lo at [ebp+8], so the add after the call reads
; this frame's lo, not a shared copy.
;
sum_range_rec:
        enter   0,0

        mov     eax, [ebp+8]            ; eax = lo
        cmp     eax, [ebp+12]
        jg      .empty                  ; lo > hi (signed): empty range

        inc     eax                     ; eax = lo + 1
        push    dword [ebp+12]          ; hi
        push    eax                     ; lo + 1
        call    sum_range_rec           ; eax = sum of (lo + 1)..hi
        add     esp, 8

        add     eax, [ebp+8]            ; eax += lo
        leave
        ret

.empty:
        xor     eax, eax                ; the base case is 0
        leave
        ret

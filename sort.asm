;
; sort.asm - qsort_asm, a recursive quicksort callable from C.
;
; This is your starting point: it assembles and links as-is, so the build
; works before you write any code. Right now it does nothing, which makes
; the benchmark print "NOT SORTED" and "Match: NO". Your job is to replace
; that with the sort described below.
;
; The contract, from bench.c:
;
;       int n                     [ebp+12]
;       int *arr                  [ebp+8]
;
; Sort n 32-bit signed integers in place, ascending. This is the C-facing
; routine. It must obey cdecl (prologue, args at [ebp+8]+, return in eax,
; preserve ebx/esi/edi/ebp, clean arguments after every call it makes). The
; manual lets you use any convention you document for the internal recursive
; routine, but the outer one is fixed.
;
; Requirements from the manual:
;
;   * Recursive. An iterative sort with an explicit stack array does not
;     satisfy the activity.
;   * Lomuto partition with the last element as pivot (the manual's scheme).
;   * No calls into the C standard library.
;   * Clean the arguments off the stack after each call. The next pop
;     otherwise loads an argument into a register you promised to
;     preserve, and the outer call's array base is gone.
;
; The manual's pseudocode:
;
;   qsort(arr, lo, hi):
;       if lo >= hi: return
;       p = partition(arr, lo, hi)
;       qsort(arr, lo, p - 1)
;       qsort(arr, p + 1, hi)
;
;   partition(arr, lo, hi):
;       pivot = arr[hi]
;       i = lo - 1
;       for j = lo to hi - 1:
;           if arr[j] <= pivot:
;               i = i + 1
;               swap arr[i], arr[j]
;       swap arr[i + 1], arr[hi]
;       return i + 1
;

; Windows C puts a leading underscore on every exported name. Linux C does
; not. The Makefile passes -d ELF_TYPE on Linux. This block then respells
; the names below to match. asm_io.inc does the same for _asm_main in the
; bootcamp blocks. Leave this block alone.
%ifdef ELF_TYPE
  %define _qsort_asm qsort_asm
  section .note.GNU-stack noalloc noexec nowrite progbits
%endif

segment .text
        global  _qsort_asm
_qsort_asm:
        enter   0,0
        pusha

        mov     ecx, [ebp+12]       ; n
        cmp     ecx, 1
        jle     .out                ; n <= 1 sorts itself
        dec     ecx                 ; hi = n - 1
        push    ecx                 ; hi
        push    dword 0             ; lo
        push    dword [ebp+8]       ; arr
        call    qsort_inner
        add     esp, 12             ; clean up arguments
.out:
        popa
        mov     eax, 0
        leave
        ret

partition:
        enter   0,0
        push    ebx
        push    esi
        push    edi
        mov     esi, [ebp+8]        ; arr
        mov     edx, [ebp+12]       ; j = lo
        mov     ecx, edx
        dec     ecx                 ; i = lo - 1
        mov     eax, [ebp+16]
        mov     edi, [esi+eax*4]    ; pivot = arr[hi]

.loop:  cmp     edx, [ebp+16]
        jge     .end                ; j reached hi
        mov     eax, [esi+edx*4]    ; arr[j]
        cmp     eax, edi
        jg      .next               ; too big: skip the swap
        inc     ecx                 ; small region grows by one

        ; swap arr[i] and arr[j]: eax already holds arr[j]
        mov     ebx, [esi+ecx*4]
        mov     [esi+edx*4], ebx    ; arr[j] = old arr[i]
        mov     [esi+ecx*4], eax    ; arr[i] = old arr[j]

.next:  
        inc     edx
        jmp     .loop

.end:   
        inc     ecx                 ; i + 1 = the pivot's final slot
        mov     edx, [ebp+16]

        ; swap arr[i+1] and arr[hi]: edi already holds arr[hi]
        mov     ebx, [esi+ecx*4]
        mov     [esi+edx*4], ebx    ; arr[hi] = old arr[i+1]
        mov     [esi+ecx*4], edi    ; arr[i+1] = pivot
        mov     eax, ecx            ; return p
        
        ; restore in reverse order of the pushes
        pop     edi
        pop     esi
        pop     ebx
        leave
        ret

qsort_inner:
        enter   4,0                 ; one local for p
        mov     eax, [ebp+12]
        cmp     eax, [ebp+16]
        jge     .done               ; lo >= hi
        push    dword [ebp+16]      ; hi
        push    dword [ebp+12]      ; lo
        push    dword [ebp+8]       ; arr
        call    partition
        add     esp, 12
        mov     [ebp-4], eax        ; p
        dec     eax                 ; left half: lo .. p-1
        push    eax
        push    dword [ebp+12]
        push    dword [ebp+8]
        call    qsort_inner
        add     esp, 12

        ; right half: p+1 .. hi
        mov     eax, [ebp-4]        ; reload p
        inc     eax                 ; p + 1
        push    dword [ebp+16]      ; hi
        push    eax                 ; lo = p + 1
        push    dword [ebp+8]       ; arr
        call    qsort_inner
        add     esp, 12

.done:  
        leave
        ret

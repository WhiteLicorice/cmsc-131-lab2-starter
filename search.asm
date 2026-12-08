;
; search.asm - bsearch_asm, a recursive binary search callable from C.
;
; This is your starting point: it assembles and links as-is, so the build
; works before you write any code. Right now it always returns 0, which
; makes the benchmark report a match at index 0 for any key. Your job is to
; replace that with the search described below.
;
; The contract, from bench.c:
;
;       int key                    [ebp+16]
;       int n                      [ebp+12]
;       int *arr                   [ebp+8]
;
; Return the index of key in the sorted array, or -1 if it is absent.
; Preserve ebx/esi/edi/ebp, return in eax, and obey cdecl for the outer
; routine (the internal recursive one may use any convention you document).
;
; Requirements from the manual:
;
;   * Recursive.
;   * Compute the midpoint as lo + (hi - lo) / 2, never (lo + hi) / 2.
;     The sum can overflow 32 bits on large arrays. The difference cannot.
;     This exact bug lived in the Java standard library for nine years.
;   * An absent key returns -1.
;   * An empty array and a single-element array must behave.
;   * No calls into the C standard library.
;
; The manual's pseudocode:
;
;   bsearch(arr, lo, hi, key):
;       if lo > hi: return -1
;       mid = lo + (hi - lo) / 2
;       if arr[mid] == key: return mid
;       if arr[mid] < key:  return bsearch(arr, mid + 1, hi, key)
;       else:               return bsearch(arr, lo, mid - 1, key)
;

; Windows C puts a leading underscore on every exported name. Linux C does
; not. The Makefile passes -d ELF_TYPE on Linux. This block then respells
; the names below to match. asm_io.inc does the same for _asm_main in the
; bootcamp blocks. Leave this block alone.
%ifdef ELF_TYPE
  %define _bsearch_asm bsearch_asm
  section .note.GNU-stack noalloc noexec nowrite progbits
%endif

segment .text
        global  _bsearch_asm
_bsearch_asm:
        enter   0,0
        push    ebx
        push    esi

        ;
        ; TODO: search.
        ;
        ; n is a count, so the search range is lo=0, hi=n-1. An empty array
        ; has n=0, which makes hi=-1 before the first comparison. That case
        ; must return -1 immediately.
        ;
        ; For the midpoint, compute hi - lo first, halve it, then add lo.
        ; The base case runs before the midpoint, so hi - lo is never
        ; negative there and a shift halves it. If you reach for idiv
        ; instead, sign-extend with cdq. mov edx, 0 is right only for a
        ; dividend that cannot be negative.
        ;
.setup:
        mov     esi, [ebp + 8]      ; grab the address of the array
        mov     ecx, [ebp + 12]     ; grab the value of n

        ; do a preliminary check to determine if array is empty
        cmp     ecx, 0          ; check if n is 0.
        jne     .setup_found
        mov     eax, -1
        jmp     .finish

.setup_found:
        ; store hi in eax, and lo in ebx
        mov     eax, ecx
        mov     ebx, 0          ; value of lo
        sub     eax, 1          
        mov     edx, eax        ; value of hi

        push    ebx             ; push lo
        push    edx             ; push hi
        push    esi             ; push address
        push    [ebp + 16]      ; push key

        call    .binary_search      

        add     esp, 16  

.finish:
        pop     esi
        pop     ebx
        leave
        ret

.binary_search:
        enter   0, 0
        push    ebx
        push    esi

        ; setup the needed values for the binary search
        mov     edx, [ebp + 8]  ; value of the key
        mov     esi, [ebp + 12] ; address of the array
        mov     ebx, [ebp + 16] ; value of hi
        mov     ecx, [ebp + 20] ; value of lo

        cmp     ecx, ebx        ; compare lo and hi
        jle     .midpoint       ; if lo <= hi, find the midpoint
        mov     eax, -1         ; otherwise return -1
        jmp     .return

.midpoint:
        ; lo + hi can overflow on huge values but lo - hi does not.
        ; this is especially true if the value is at the upper half of the array
        ; since the value gets larger and larger
        mov     eax, ebx
        sub     eax, ecx        ; eax = hi - lo
        shr     eax, 1          ; eax = eax / 2, eax contains the midpoint
        add     eax, ecx        ; eax = lo + (hi - lo) / 2

.key_check:
        cmp     edx, [esi + eax * 4]    ; compare key to array value
        jz      .return                 ; jump to found if key and array value are equal
        jg      .greater_recurse        ; jump if key is greater than the array value

.less_recurse:
        mov     ebx, eax                ; set hi to the midpoint
        sub     ebx, 1
        push    ecx
        push    ebx
        push    esi
        push    edx

        call    .binary_search
        
        add     esp, 16

        jmp     .return

.greater_recurse:
        mov     ecx, eax                ; set lo to the midpoint
        add     ecx, 1
        push    ecx
        push    ebx
        push    esi
        push    edx

        call    .binary_search

        add     esp, 16

        jmp     .return

.return:
        pop     esi
        pop     ebx
        leave
        ret
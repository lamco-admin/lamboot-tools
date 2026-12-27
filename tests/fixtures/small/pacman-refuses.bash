# pacman_refuses ARGS...: the option combinations the real pacman refuses before
# it does anything (checkargs_* in pacman 7.1.0, src/pacman/pacman.c). Prints
# pacman's message and exits 1 for one of them.
pacman_refuses() {
    local a op="" nosave="" print="" dbonly="" noscript="" asdeps="" asexplicit=""
    for a in "$@"; do
        case "$a" in
            --) break ;;
            --remove) op=R ;; --sync) op=S ;; --upgrade) op=U ;; --query) op=Q ;;
            --nosave) nosave=1 ;; --print|--print-format|--print-format=*) print=1 ;;
            --dbonly) dbonly=1 ;; --noscriptlet) noscript=1 ;;
            --asdeps) asdeps=1 ;; --asexplicit) asexplicit=1 ;;
            --*) ;;
            -*)
                [[ "$a" != *R* ]] || op=R; [[ "$a" != *S* ]] || op=S
                [[ "$a" != *U* ]] || op=U; [[ "$a" != *Q* ]] || op=Q
                [[ "$a" != *n* ]] || nosave=1; [[ "$a" != *p* ]] || print=1 ;;
        esac
    done
    local one="" two=""
    case "$op" in R|S|U)
        if [[ -n "$print" && -n "$dbonly" ]]; then one=--print two=--dbonly
        elif [[ -n "$print" && -n "$noscript" ]]; then one=--print two=--noscriptlet
        elif [[ "$op" == R && -n "$nosave" && -n "$print" ]]; then one=--nosave two=--print
        elif [[ "$op" == R && -n "$nosave" && -n "$dbonly" ]]; then one=--nosave two=--dbonly
        elif [[ "$op" != R && -n "$asdeps" && -n "$asexplicit" ]]; then one=--asdeps two=--asexplicit
        fi ;;
    esac
    [[ -n "$one" ]] || return 0
    printf "error: invalid option: '%s' and '%s' may not be used together\n" "$one" "$two" >&2
    exit 1
}

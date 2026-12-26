# shellcheck shell=bash
# AMBARDFIR Linux v3.1 - Sellado encadenado de los registros (Forensic_Seals.jsonl).
#
# MISMO FORMATO que Windows\Sistema\lib\journal_seal.ps1, byte a byte:
#   {"seq":N,"utc":"...","host":"...","account":"...","case":"...","evidence":"...",
#    "examiner":"...","reason":"...","files":[{"path":"...","bytes":N,"sha256":"..."}],
#    "prev":"<64 hex>","chain":"<64 hex>"}
#   chain = SHA-256 (UTF-8) del sello sin el campo "chain"; prev = chain del anterior
#   (64 ceros en el primero). Escapado JSON: \" \\ y \u00XX para los controles.
# Un sello escrito aqui se verifica con Verificar-Sellos.bat y viceversa (con -Remap
# para traducir las rutas entre sistemas).
#
# QUE DEMUESTRA y QUE NO: lo mismo que la version de Windows. Lo sellado no ha cambiado
# despues del sello y no falta ningun sello intermedio. NO protege frente a quien pueda
# reescribir todos los archivos y recalcular la cadena: por eso el hash del ultimo sello
# se anota FUERA del equipo (formulario de cadena de custodia).

SEAL_GENESIS='0000000000000000000000000000000000000000000000000000000000000000'

sha256_str()  { printf '%s' "$1" | sha256sum | cut -d' ' -f1; }
# SHA-256 de los primeros N bytes de un archivo. Vacio si el archivo es mas corto (truncado).
sha256_prefix() {
    local f="$1" n="$2" sz
    sz="$(stat -c %s -- "$f" 2>/dev/null)" || return 1
    [ "$sz" -lt "$n" ] && { printf ''; return 0; }
    head -c "$n" -- "$f" | sha256sum | cut -d' ' -f1
}

# Escapado JSON identico a ConvertTo-JsonString (byte a byte, sin tocar el UTF-8).
# Se anade un salto final para que awk vea tambien los saltos de linea FINALES del texto:
# cada salto entre registros sale como \u000a, igual que en Windows.
json_str() {
    printf '%s\n' "$1" | LC_ALL=C awk 'BEGIN { ORS = ""; for (i = 1; i < 32; i++) ctl[sprintf("%c", i)] = sprintf("\\u%04x", i) }
        { if (NR > 1) printf "\\u000a"
          n = length($0); o = ""
          for (i = 1; i <= n; i++) { c = substr($0, i, 1)
              if (c == "\\") o = o "\\\\"; else if (c == "\"") o = o "\\\""; else if (c in ctl) o = o ctl[c]; else o = o c }
          printf "%s", o }'
    return 0
}
# Inverso exacto y SECUENCIAL (una sustitucion global confundiria "\\ubead" con \uXXXX).
# printf -v y no $(...): una sustitucion de orden borraria el \u000a decodificado. Quien
# recoja el resultado con $(...) debe protegerlo igual (centinela, vease seal_verify).
json_unstr() {
    local s="$1" o='' c n u
    while [ -n "$s" ]; do
        c="${s:0:1}"
        if [ "$c" = '\' ] && [ "${#s}" -ge 2 ]; then
            n="${s:1:1}"
            if [ "$n" = 'u' ] && [ "${#s}" -ge 6 ]; then
                printf -v u "\\u${s:2:4}"; o="$o$u"; s="${s:6}"; continue
            fi
            o="$o$n"; s="${s:2}"; continue
        fi
        o="$o$c"; s="${s:1}"
    done
    printf '%s' "$o"
}

# seal_track <archivo>: anade un registro a la lista acumulada que cubre cada sello.
seal_track() {
    [ -n "${LOG_DIR:-}" ] && [ -d "$LOG_DIR" ] || return 0
    local l="$LOG_DIR/Sellos_lista.txt"
    grep -qxF -- "$1" "$l" 2>/dev/null || printf '%s\n' "$1" >> "$l"
}

# Bloqueo ENTRE SISTEMAS (Windows y Linux sobre la misma carpeta, p. ej. un USB compartido o
# /mnt/c en WSL): flock no lo ve Windows. Ademas de flock, se crea Forensic_Seals.lock junto a
# Forensic_Seals.jsonl por creacion EXCLUSIVA (set -C = O_EXCL), con el contenido
# "linux|equipo|pid|UTC" (Windows escribe "windows|equipo|pid|UTC" en el mismo archivo).
# Se reintenta cada 0,2 s hasta AMB_SEAL_LOCK_WAIT segundos (60 por defecto). Un bloqueo con mas
# de 300 s (proceso muerto) se registra con su contenido (error estandar, diario y, como en
# Windows, el motivo del propio sello: SL_NOTA), se elimina y se reintenta.
# seal_lock_get <archivo_bloqueo> -> 0 obtenido, 1 no obtenido.
seal_lock_get() {
    local lock="$1" host utc i=0 max m c n
    max=$(( ${AMB_SEAL_LOCK_WAIT:-60} * 5 ))
    host="$(amb_host)"; SL_NOTA=''
    while :; do
        utc="$(utcnow)"
        ( set -C; printf 'linux|%s|%s|%s\n' "$host" "$$" "$utc" > "$lock" ) 2>/dev/null && return 0
        m="$(stat -c %Y -- "$lock" 2>/dev/null)"
        if [ -n "$m" ] && [ $(( $(epoch) - m )) -gt 300 ]; then
            c="$(head -c 200 -- "$lock" 2>/dev/null | tr -d '\r\n')"; [ -n "$c" ] || c='(ilegible)'
            n="cerrojo de sellado CADUCADO (mas de 300 s) eliminado: $lock [$c]"
            printf 'AVISO: %s\n' "$n" >&2
            log_event "Bloqueo de sellos: $n." "SELLO" "AVISO" >&2
            SL_NOTA="$SL_NOTA [$n]"
            rm -f -- "$lock"; continue
        fi
        [ "$i" -ge "$max" ] && return 1
        i=$((i + 1)); sleep 0.2
    done
}

# seal_emit <carpeta_logs> <motivo> [archivos...]: anade UN sello. Imprime "<seq> <chain>".
seal_emit() {
    local dir="$1" reason="$2"; shift 2
    local sf="$dir/Forensic_Seals.jsonl" prev="$SEAL_GENESIS" seq=1 last files='' p len sha body chain
    local -A visto=()
    [ -d "$dir" ] || return 1
    # Sin awk el escapado JSON saldria vacio y el sello no seria verificable: no se emite.
    command -v awk >/dev/null 2>&1 || { printf 'ERROR: falta awk; no se emite el sello.\n' >&2; return 1; }
    (
        # Exclusion mutua: dos sellos a la vez bifurcarian la cadena. Sin el bloqueo NO se
        # escribe: un sello sin exclusion podria bifurcarla.
        if command -v flock >/dev/null 2>&1 && ! flock -w "${AMB_SEAL_LOCK_WAIT:-60}" 9; then
            printf 'ERROR: no se obtuvo el bloqueo de %s en %s s; no se emite el sello.\n' "$sf" "${AMB_SEAL_LOCK_WAIT:-60}" >&2
            exit 1
        fi
        if ! seal_lock_get "$dir/Forensic_Seals.lock"; then
            printf 'ERROR: %s esta bloqueado por otro proceso (Windows o Linux) desde hace menos de 300 s; no se obtuvo en %s s; no se emite el sello.\n' "$dir/Forensic_Seals.lock" "${AMB_SEAL_LOCK_WAIT:-60}" >&2
            exit 1
        fi
        # Se libera al salir del subshell, tambien por error o senal (TERM/HUP ejecutan EXIT).
        trap 'rm -f -- "$dir/Forensic_Seals.lock"' EXIT
        reason="$reason$SL_NOTA"
        if [ -s "$sf" ]; then
            last="$(grep -v '^[[:space:]]*$' "$sf" | tail -n1 | tr -d '\r')"
            if [[ "$last" =~ ,\"chain\":\"([0-9a-f]{64})\"\}$ ]]; then prev="${BASH_REMATCH[1]}"
            else reason="[CADENA INTERRUMPIDA: el sello anterior es ilegible] $reason"
                 printf 'AVISO: el ultimo sello esta danado; se abre un tramo nuevo de la cadena.\n' >&2
            fi
            if [[ "$last" =~ ^\{\"seq\":([0-9]+), ]]; then seq=$((BASH_REMATCH[1] + 1))
            else seq=$(( $(grep -vc '^[[:space:]]*$' "$sf") + 1 )); fi
        fi
        local -a cands=("$@")
        if [ -f "$dir/Sellos_lista.txt" ]; then
            cands+=("$dir/Sellos_lista.txt")
            while IFS= read -r p || [ -n "$p" ]; do cands+=("$p"); done < "$dir/Sellos_lista.txt"
        fi
        for p in "${cands[@]}"; do
            [ -n "$p" ] && [ -z "${visto[$p]:-}" ] || continue
            visto[$p]=1
            [ -f "$p" ] || continue
            len="$(stat -c %s -- "$p")"; sha="$(sha256_prefix "$p" "$len")"
            [ -n "$files" ] && files="$files,"
            files="$files{\"path\":\"$(json_str "$p")\",\"bytes\":$len,\"sha256\":\"$sha\"}"
        done
        body="{\"seq\":$seq,\"utc\":\"$(utcnow)\",\"host\":\"$(json_str "$(amb_host)")\",\"account\":\"$(json_str "$(amb_account)")\""
        body="$body,\"case\":\"$(json_str "${FORENSIC_CASE:-}")\",\"evidence\":\"$(json_str "${FORENSIC_EVID:-}")\""
        body="$body,\"examiner\":\"$(json_str "${FORENSIC_EXAMINER:-}")\",\"reason\":\"$(json_str "$reason")\""
        body="$body,\"files\":[$files],\"prev\":\"$prev\"}"
        chain="$(sha256_str "$body")"
        printf '%s,"chain":"%s"}\n' "${body%\}}" "$chain" >> "$sf"
        printf '%s %s\n' "$seq" "$chain"
    ) 9>>"$dir/.Forensic_Seals.lock"
}

# seal_verify <carpeta_logs> [PREFIJO_ANTIGUO=PREFIJO_NUEVO] -> 0 correcto, 1 incidencias, 2 sin sellos
# Con un prefijo nuevo que empieza por "/" las barras invertidas restantes pasan a "/"
# (sellos de Windows verificados en Linux, p. ej. "C:\=/mnt/c/").
seal_verify() {
    local dir="$1" remap="${2:-}" sf="$1/Forensic_Seals.jsonl" oldp='' newp='' prev="$SEAL_GENESIS"
    local errors=0 n=0 line chain body='' seqt rest pj path len exp got total motivo q
    if [ -n "$remap" ] && [ "${remap#*=}" != "$remap" ]; then oldp="${remap%%=*}"; newp="${remap#*=}"; fi
    if [ ! -s "$sf" ]; then printf 'SIN SELLOS: no existe %s o esta vacio.\n' "$sf"; return 2; fi
    total="$(grep -vc '^[[:space:]]*$' "$sf")"
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$'\r'}"; [ -z "${line//[[:space:]]/}" ] && continue
        n=$((n + 1))
        if ! [[ "$line" =~ ,\"chain\":\"([0-9a-f]{64})\"\}$ ]]; then
            printf '[FALLO] Linea %s: formato de sello no reconocido.\n' "$n"; errors=$((errors + 1)); continue
        fi
        chain="${BASH_REMATCH[1]}"; body="${line%,\"chain\":*}}"
        seqt='?'; [[ "$body" =~ ^\{\"seq\":([0-9]+), ]] && seqt="${BASH_REMATCH[1]}"
        if [ "$(sha256_str "$body")" != "$chain" ]; then
            printf '[FALLO] Sello %s: su contenido NO corresponde a su hash (sello modificado).\n' "$seqt"; errors=$((errors + 1))
        fi
        if ! [[ "$body" =~ ,\"prev\":\"([0-9a-f]{64})\"\}$ ]] || [ "${BASH_REMATCH[1]}" != "$prev" ]; then
            printf '[FALLO] Sello %s: no se encadena con el sello anterior (sello eliminado, insertado o reordenado).\n' "$seqt"; errors=$((errors + 1))
        fi
        prev="$chain"
        rest="$body"
        while [[ "$rest" =~ \{\"path\":\"(([^\"\\]|\\.)*)\",\"bytes\":([0-9]+),\"sha256\":\"([0-9a-f]{64})\"\} ]]; do
            pj="${BASH_REMATCH[1]}"; len="${BASH_REMATCH[3]}"; exp="${BASH_REMATCH[4]}"
            rest="${rest#*"${BASH_REMATCH[0]}"}"
            # Centinela "x": $(...) no debe comerse los saltos de linea finales de la ruta.
            path="$(json_unstr "$pj"; printf x)"; path="${path%x}"
            if [ -n "$oldp" ] && [ "${path:0:${#oldp}}" = "$oldp" ]; then
                path="$newp${path:${#oldp}}"
                [ "${newp:0:1}" = "/" ] && path="${path//\\//}"
            fi
            if [ ! -f "$path" ]; then
                printf '[AVISO] Sello %s: no se encuentra %s (use el remapeo si se movio).\n' "$seqt" "$path"; errors=$((errors + 1)); continue
            fi
            got="$(sha256_prefix "$path" "$len")"
            if [ -z "$got" ]; then
                printf '[FALLO] Sello %s: %s es MAS CORTO que cuando se sello (truncado).\n' "$seqt" "$path"; errors=$((errors + 1))
            elif [ "$got" != "$exp" ]; then
                printf '[FALLO] Sello %s: los primeros %s bytes de %s han CAMBIADO desde el sello.\n' "$seqt" "$len" "$path"; errors=$((errors + 1))
            fi
        done
    done < "$sf"
    # shellcheck disable=SC2034  # lo lee verificar_sellos.sh (--esperado)
    SV_ULTIMO="$prev"
    printf 'Sellos verificados: %s. Hash del ultimo sello: %s\n' "$total" "$prev"
    # Lo escrito despues del ultimo sello no lo cubre ninguno: no es una incidencia, pero se dice. Es
    # lo que queda cuando la sesion se corta sin su sello de cierre.
    motivo=''; [[ "$body" =~ ,\"reason\":\"(([^\"\\]|\\.)*)\" ]] && motivo="$(json_unstr "${BASH_REMATCH[1]}")"
    case "$motivo" in "Cierre "*) ;; *) printf '[NOTA] El ultimo sello no es de cierre (motivo: %s): la sesion sigue abierta o se corto.\n' "$motivo" ;; esac
    rest="$body"
    while [[ "$rest" =~ \{\"path\":\"(([^\"\\]|\\.)*)\",\"bytes\":([0-9]+),\"sha256\":\"([0-9a-f]{64})\"\} ]]; do
        pj="${BASH_REMATCH[1]}"; len="${BASH_REMATCH[3]}"; rest="${rest#*"${BASH_REMATCH[0]}"}"
        path="$(json_unstr "$pj"; printf x)"; path="${path%x}"
        if [ -n "$oldp" ] && [ "${path:0:${#oldp}}" = "$oldp" ]; then
            path="$newp${path:${#oldp}}"
            [ "${newp:0:1}" = "/" ] && path="${path//\\//}"
        fi
        case "$path" in *.log) [ -f "$path" ] || continue ;; *) continue ;; esac
        # El asiento que anuncia el propio sello siempre queda detras de el.
        q="$(tail -c "+$((len + 1))" -- "$path" | grep -v 'Sello encadenado n\.' | grep -c '[^[:space:]]')"
        [ "$q" -gt 0 ] && printf '[NOTA] %s: %s linea(s) posteriores al ultimo sello, sin sellar.\n' "$path" "$q"
    done
    printf 'Compare ese hash con el anotado en el formulario de cadena de custodia: si no coincide,\n'
    printf 'se han eliminado sellos finales o se ha regenerado la cadena completa.\n'
    if [ "$errors" -eq 0 ]; then
        printf 'RESULTADO: CORRECTO - lo sellado no ha cambiado y no falta ningun sello intermedio HASTA EL ULTIMO SELLO PRESENTE.\n'
        return 0
    fi
    printf 'RESULTADO: %s INCIDENCIA(S) - vease el detalle arriba.\n' "$errors"
    return 1
}

# sellar <motivo>: sella los registros de la sesion y muestra el hash al operador.
sellar() {
    [ -n "${LOG_DIR:-}" ] && [ -d "$LOG_DIR" ] || return 0
    local out seq chain
    if ! out="$(seal_emit "$LOG_DIR" "$1" "$LOG_DIR/Forensic_Journal_Global.log" "$LOG_DIR/Forensic_Commands.log" "${TOOLS_INV:-}")"; then
        msg_err "No se pudo emitir el sello de registros ($1)." "The log seal could not be emitted ($1)."
        log_event "ERROR: no se pudo emitir el sello encadenado '$1' (bloqueo de Forensic_Seals.jsonl no obtenido o falta awk). Los registros de este tramo quedaran cubiertos por el siguiente sello." "SELLO" "ERROR"
        return 1
    fi
    seq="${out%% *}"; chain="${out#* }"
    printf '%s[i] %s %s: %s%s\n' "$C_DIM" "$(T 'Sello de registros n.' 'Log seal no.')" "$seq" "$chain" "$C_RESET"
    LAST_SEAL="$chain"
    log_event "Sello encadenado n.$seq emitido sobre los registros de la sesion ($LOG_DIR/Forensic_Seals.jsonl). Hash del sello: $chain"
}

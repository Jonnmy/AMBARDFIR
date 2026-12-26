# shellcheck shell=bash
# AMBARDFIR Linux v3.1 - Herramientas, inventario, ejecucion protegida, hash y testigos.
# Equivalente de :ACQUIRE + forensic_wrapper.ps1, :HASH_EVIDENCE, :MARK_PARTIAL y del
# inventario Herramientas_SHA256.txt de la version de Windows.

# ---------------------------------------------------------------------------
# Resolucion de herramientas. Se prefiere SIEMPRE la copia del medio del examinador
# (Linux/herramientas/bin, binarios estaticos); si no esta, la del sistema, y entonces se
# declara: un binario del equipo analizado puede estar manipulado.
# ---------------------------------------------------------------------------
tool_path() {
    local n="$1"
    if [ -x "$AMB_TOOLS/bin/$n" ]; then printf '%s' "$AMB_TOOLS/bin/$n"; return 0; fi
    if [ "$n" = "uac" ] && [ -x "$AMB_TOOLS/uac/uac" ]; then printf '%s' "$AMB_TOOLS/uac/uac"; return 0; fi
    if [ "$n" = lime ]; then lime_ko; return; fi
    command -v -- "$n" 2>/dev/null
}
# lime_ko: modulo de LiME del medio del examinador para el kernel en marcha (no es un ejecutable).
lime_ko() {
    local k="$AMB_TOOLS/lime/lime-$(uname -r).ko"
    [ -f "$k" ] || k="$(find "$AMB_TOOLS/lime" -maxdepth 1 -name "lime*$(uname -r)*.ko" 2>/dev/null | head -n1)"
    [ -n "$k" ] && [ -f "$k" ] && printf '%s' "$k"
}
tool_origin() {
    case "$1" in "$AMB_TOOLS"/*) printf 'MEDIO DEL EXAMINADOR' ;; '') printf 'NO DISPONIBLE' ;; *) printf 'SISTEMA ANALIZADO' ;; esac
}
# Version: primera linea no vacia de --version / -V / -v (con limite de tiempo).
tool_version() {
    local b="$1" o f
    [ -n "$b" ] || { printf 'no disponible'; return; }
    # UAC solo responde ejecutado desde su carpeta.
    case "$b" in */uac) o="$(cd -- "$(dirname -- "$b")" && timeout 10 ./uac -V </dev/null 2>&1 | head -n1)"; printf '%s' "${o:-version no interrogable}"; return ;; esac
    # Un modulo de kernel no se ejecuta: se anota para que kernel esta compilado.
    case "$b" in *.ko) o="$(modinfo -F vermagic -- "$b" 2>/dev/null | head -n1)"; printf '%s' "${o:-version no interrogable}"; return ;; esac
    for f in --version -V -v version; do
        o="$(timeout 10 "$b" "$f" </dev/null 2>&1 | grep -v '^[[:space:]]*$' | head -n1)"
        if [ -n "$o" ] && ! printf '%s' "$o" | grep -qiE 'unrecognized|invalid|unknown option|illegal|usage'; then
            printf '%s' "$o" | tr -d '\r' | cut -c1-160; return
        fi
    done
    printf 'version no interrogable'
}

AMB_TOOL_LIST="avml lime insmod uac dc3dd dcfldd dd ewfacquire ewfverify ewfinfo rsync tar sha256sum sha1sum md5sum blockdev lsblk findmnt qemu-img virsh VBoxManage vmrun docker podman adb cryptsetup blkid"

# Inventario de la sesion: ruta, origen, version y SHA-256 de cada herramienta y del
# propio codigo del framework. Un archivo por sesion (no se sobrescribe).
tools_inventory() {
    local n p
    TOOLS_INV="$LOG_DIR/Herramientas_SHA256_$(utcnow COMPACT).txt"
    {
        printf '# Inventario de herramientas - AMBARDFIR Linux %s - %s UTC\n' "$AMB_VERSION" "$(utcnow)"
        printf '# Equipo: %s  Cuenta: %s  Kernel: %s\n' "$(amb_host)" "$(amb_account)" "$(uname -sr)"
        printf '# Motor de hash: %s (%s)\n' "$(tool_path sha256sum)" "$(tool_origin "$(tool_path sha256sum)")"
        printf '# Formato: nombre | origen | ruta | version | sha256\n'
        for n in $AMB_TOOL_LIST; do
            p="$(tool_path "$n")"
            [ -n "$p" ] || { printf '%s | NO DISPONIBLE | - | - | -\n' "$n"; continue; }
            printf '%s | %s | %s | %s | %s\n' "$n" "$(tool_origin "$p")" "$p" "$(tool_version "$p")" "$(sha256sum -- "$p" 2>/dev/null | cut -d' ' -f1)"
        done
        printf '# Codigo del framework\n'
        find "$AMB_ROOT" -maxdepth 2 -type f \( -name '*.sh' \) -print0 | sort -z | xargs -0 sha256sum 2>/dev/null
    } > "$TOOLS_INV"
    seal_track "$TOOLS_INV"
    log_event "Inventario de herramientas (origen, version y SHA-256 de cada binario y del codigo del framework) generado en $TOOLS_INV."
}

# ---------------------------------------------------------------------------
# acquire <etiqueta> <version> <log_errores|-> -- comando args...
# Ejecuta la herramienta en su PROPIA sesion (setsid): un CTRL+C en la terminal no le
# llega. El framework lo intercepta y pregunta; solo con confirmacion se aborta.
# Devuelve el codigo real de la herramienta, o 2 si se aborto por el operador
# (mismo contrato 0/1/2 que forensic_wrapper.ps1; un codigo 2 propio de la
# herramienta se registra tal cual en Forensic_Commands.log).
# ---------------------------------------------------------------------------
# shellcheck disable=SC2034  # ACQ_* y HE_REP los leen amb_cierre_senal/amb_ctrl_c (ambardfir.sh)
acquire() {
    local label="$1" ver="$2" elog="$3"; shift 4
    local t0 u0 u1 rc cpid amb_int=0 aborted=0 cmdtxt prev_int
    cmdtxt="$(printf '%q ' "$@")"
    t0="$(epoch)"; u0="$(utcnow)"
    printf '%s[*] %s: %s%s\n' "$C_TITLE" "$label" "$cmdtxt" "$C_RESET"
    msg_info "CTRL+C no interrumpe la herramienta: pide confirmación antes de abortar." "CTRL+C does not interrupt the tool: it asks for confirmation before aborting."
    # Se guarda el manejador de CTRL+C de la sesion para restaurarlo al terminar.
    prev_int="$(trap -p INT)"
    trap 'amb_int=1' INT
    # La herramienta va en su PROPIO grupo de procesos: el CTRL+C del terminal no le llega y,
    # si se confirma el aborto, se termina el grupo entero. "setsid -w" (util-linux 2.25 o
    # posterior); en util-linux antiguo (p. ej. 2.23 de Oracle Linux 7) se usa el control de
    # trabajos de bash (set -m), que tambien crea un grupo de procesos propio.
    # Entrada </dev/null explicita: sin ella, en modo set -m una herramienta que lea la entrada
    # (p. ej. "adb shell") se detendria por SIGTTIN o se comeria lo que teclea el examinador.
    if [ -z "${AMB_SETSID_W:-}" ]; then
        if setsid -w true >/dev/null 2>&1; then AMB_SETSID_W=1; else AMB_SETSID_W=0; fi
    fi
    local -a pre=()
    if [ "$AMB_SETSID_W" = 1 ]; then pre=(setsid -w); else set -m; fi
    if [ -n "$elog" ] && [ "$elog" != "-" ]; then
        ${pre[@]+"${pre[@]}"} "$@" </dev/null 2> >(tee -a "$elog" >&2) &
    else
        ${pre[@]+"${pre[@]}"} "$@" </dev/null &
    fi
    cpid=$!
    [ "$AMB_SETSID_W" = 1 ] || set +m
    # Datos de la herramienta en curso: si llega TERM/HUP, el manejador de la sesion termina
    # su grupo de procesos y lo registra (amb_cierre_senal en ambardfir.sh).
    ACQ_CPID="$cpid"; ACQ_LABEL="$label"; ACQ_VER="$ver"; ACQ_CMD="$cmdtxt"; ACQ_U0="$u0"; ACQ_T0="$t0"
    while :; do
        wait "$cpid"; rc=$?
        if [ "$amb_int" = 1 ]; then
            amb_int=0
            if kill -0 "$cpid" 2>/dev/null; then
                echo
                if confirmar "¿Abortar la adquisición en curso? La evidencia quedará INCOMPLETA." "Abort the running acquisition? The evidence will be INCOMPLETE."; then
                    kill -TERM -- "-$cpid" 2>/dev/null || kill -TERM "$cpid" 2>/dev/null
                    aborted=1; wait "$cpid" 2>/dev/null; rc=2; break
                fi
                msg_info "Se continúa." "Continuing."
                continue
            fi
        fi
        kill -0 "$cpid" 2>/dev/null || break
    done
    # Si la herramienta acabo mientras se atendia un CTRL+C, el ultimo "wait" devolvio 130 (la
    # senal), no su codigo: se recoge el codigo REAL (bash conserva el estado del hijo).
    if [ "$aborted" = 0 ]; then wait "$cpid" 2>/dev/null; rc=$?; fi
    ACQ_CPID=''
    if [ -n "$prev_int" ]; then eval "$prev_int"; else trap - INT; fi
    u1="$(utcnow)"
    log_cmd "$label" "$ver" "$cmdtxt" "$u0" "$u1" "$(( $(epoch) - t0 ))" "$rc"
    if [ "$aborted" = 1 ]; then
        log_event "$label ABORTADO por el operador (CTRL+C confirmado). La salida queda INCOMPLETA." "$label" "ABORTADO"
    elif [ "$rc" -eq 0 ]; then
        log_event "comando: $cmdtxt | herramienta: $ver | duracion: $(duracion $(( $(epoch) - t0 ))) | codigo: 0" "$label" "EXITO"
    else
        log_event "comando: $cmdtxt | herramienta: $ver | duracion: $(duracion $(( $(epoch) - t0 ))) | codigo: $rc" "$label" "ERROR"
    fi
    seal_track "$LOG_DIR/Forensic_Commands.log"
    ACQ_ABORTED="$aborted"
    return "$rc"
}

# acquire_salida <etiqueta> <version> <archivo> -- comando args...: como acquire (codigo y
# duracion REALES en Forensic_Commands.log), pero la salida y los errores de la herramienta
# se ANADEN a <archivo>, que pasa a la lista de sellos. Para consultas que dejan un informe.
acquire_salida() {
    local label="$1" ver="$2" f="$3" rc; shift 4
    acquire "$label" "$ver" "-" -- sh -c 'o="$1"; shift; exec "$@" >> "$o" 2>&1' sh "$f" "$@"; rc=$?
    seal_track "$f"
    return "$rc"
}

# ---------------------------------------------------------------------------
# hash_evidence <objetivo> <FILE|DIR|SEGMENTOS> <informe> <etiqueta> [PARCIAL|NOVERIF]
# SEGMENTOS: <objetivo> es la ruta base de una imagen EnCase; se hashean todos sus segmentos
# (<base>.E01 ... .E99, .EAA ...). DIR sobre la carpeta de evidencia excluye su
# Forensic_Journal.log, que sigue creciendo (lo cubren los sellos). El propio informe se excluye por
# inodo (-samefile), no por nombre: un archivo de la evidencia que se llame igual se hashea.
# SHA-256 SIEMPRE (F-09): el operador solo elige si ANADE MD5 y/o SHA-1 (interoperabilidad);
# no existe la opcion "sin hash". La eleccion (HE_MODO, lista de algoritmos) se reutiliza
# dentro de la misma operacion; el llamador lo vacia al empezar. Un HE_MODO sin SHA256
# (p. ej. "MD5" o "NINGUNO" de una version anterior) no lo evita: SHA-256 va siempre primero.
# El informe tiene una seccion por algoritmo y dice que acredita y que no; si en alguna el
# numero de hashes no coincide con el de archivos, se marca INCOMPLETO.
# ---------------------------------------------------------------------------
# hash_contar <informe>: lineas de hash (las de nombres con \ o salto de linea empiezan por "\").
hash_contar() { grep -c '^\\\?[0-9a-f]\{32,\} ' -- "$1"; }
# shellcheck disable=SC2034  # ACQ_* y HE_REP los leen amb_cierre_senal/amb_ctrl_c (ambardfir.sh)
hash_evidence() {
    local tgt="$1" modo="$2" rep="$3" label="$4" estado="${5:-}" r tool n_f n_h a an algs='' hechos='' incompleto='' antes exj=''
    local -a segs=()
    echo
    if [ -z "${HE_MODO:-}" ]; then
        titulo "HASH DE LA EVIDENCIA" "EVIDENCE HASH"
        [ "$estado" = "PARCIAL" ] && msg_warn "La adquisición NO se completó. Se hashea solo lo que sí se copió." "The acquisition did NOT complete. Only what was copied is hashed."
        [ "$estado" = "NOVERIF" ] && msg_warn "NO se pudo comprobar cuánto recogió la herramienta. Se hashea el resultado tal cual." "Could not check how much the tool collected. The result is hashed as is."
        msg_info "SHA-256 se calcula SIEMPRE. MD5 y SHA-1 solo pueden añadirse como hashes adicionales." "SHA-256 is ALWAYS computed. MD5 and SHA-1 can only be added as additional hashes."
        printf '  [1] SHA-256  %s\n  [2] SHA-256 + MD5\n  [3] SHA-256 + SHA-1\n  [4] SHA-256 + MD5 + SHA-1\n' "$(T '(por defecto)' '(default)')"
        while :; do
            preguntar r "Seleccione una opción [1]: " "Select an option [1]: " 1
            case "$r" in 1) HE_MODO=SHA256 ;; 2) HE_MODO='SHA256 MD5' ;; 3) HE_MODO='SHA256 SHA1' ;; 4) HE_MODO='SHA256 MD5 SHA1' ;; *) continue ;; esac
            break
        done
        [ "$HE_MODO" != SHA256 ] && log_event "Hashes adicionales elegidos por el operador junto a SHA-256: ${HE_MODO#SHA256 }. MD5 y SHA-1 tienen colisiones practicas demostradas: solo por interoperabilidad, nunca en lugar de SHA-256."
    fi
    for a in SHA256 $HE_MODO; do
        case "$a" in SHA256|MD5|SHA1) case " $algs " in *" $a "*) ;; *) algs="$algs $a" ;; esac ;; esac
    done
    algs="${algs# }"
    {
        printf '# Hash %s - %s\n' "$(printf '%s' "$algs" | sed -e 's/SHA256/SHA-256/' -e 's/SHA1/SHA-1/' -e 's/ / + /g')" "$label"
        printf '# Objetivo: %s   Modo: %s\n' "$tgt" "$modo"
        printf '# Generado UTC: %s  Host: %s  Operador: %s\n' "$(utcnow)" "$(amb_host)" "$(amb_account)"
        [ "$estado" = "PARCIAL" ] && printf '# ESTADO: ADQUISICION PARCIAL - estos hashes acreditan estos archivos, NO que el conjunto este completo.\n'
        [ "$estado" = "NOVERIF" ] && printf '# ESTADO: NO VERIFICADO - no se pudo comprobar que lo adquirido este completo o sea fiel al origen (motivo al final de este informe y en el diario).\n'
        printf '# Alcance: hash del artefacto YA PRODUCIDO. No acredita coincidencia con ninguna fuente.\n'
    } > "$rep"
    # Informe en curso: si llega una senal (CTRL+C, TERM) a mitad, se marca INCOMPLETO.
    HE_REP="$rep"
    if [ "$modo" = DIR ]; then
        if [ -n "${EVID_DIR:-}" ] && [ "$tgt" = "$EVID_DIR" ]; then
            exj=./Forensic_Journal.log
            printf '# Excluido: Forensic_Journal.log (diario que sigue creciendo; lo cubren los sellos).\n' >> "$rep"
        fi
        # Se cuentan los NUL de -print0: un nombre con salto de linea es UN archivo.
        n_f="$(cd -- "$tgt" 2>/dev/null && find . -type f ! -samefile "$rep" ! -path "${exj:-/}" -print0 2>/dev/null | tr -cd '\000' | wc -c)"
    elif [ "$modo" = SEGMENTOS ]; then
        for r in "$tgt".[E-Z][0-9A-Z][0-9A-Z]; do [ -f "$r" ] && segs+=("$r"); done
        n_f="${#segs[@]}"; [ "$n_f" -gt 0 ] || n_f=1
        printf '# Segmentos de la imagen: %s\n' "${#segs[@]}" >> "$rep"
    else
        n_f=1
    fi
    for a in $algs; do
        case "$a" in MD5) tool=md5sum; an=MD5 ;; SHA1) tool=sha1sum; an=SHA-1 ;; *) tool=sha256sum; an=SHA-256 ;; esac
        tool="$(tool_path "$tool")"
        if [ -z "$tool" ]; then
            if [ "$a" = SHA256 ]; then
                HE_REP=''
                printf '# INCOMPLETO: no hay motor SHA-256 (sha256sum).\n' >> "$rep"; seal_track "$rep"
                msg_err "No hay motor de hash SHA-256 disponible." "No SHA-256 hash engine available."
                log_event "$label: no hay motor de hash SHA-256; $tgt queda SIN hash." "HASH" "ERROR"; return 1
            fi
            printf '# %s: NO DISPONIBLE (falta %s); se conservan los demas algoritmos.\n' "$an" "${a,,}sum" >> "$rep"
            msg_warn "No hay motor $an: se omite ese hash adicional (SHA-256 sí se calcula)." "No $an engine: that additional hash is skipped (SHA-256 is computed)."
            log_event "$label: hash adicional $an omitido (no hay motor); SHA-256 se calcula igualmente." "HASH" "AVISO"
            continue
        fi
        msg_info "Calculando hash $an de la evidencia... Esto puede tardar." "Computing $an hash of the evidence... This may take a while."
        printf '# Algoritmo: %s - motor: %s (%s)\n' "$an" "$tool" "$(tool_origin "$tool")" >> "$rep"
        antes="$(hash_contar "$rep")"
        if [ "$modo" = DIR ]; then
            ( cd -- "$tgt" && find . -type f ! -samefile "$rep" ! -path "${exj:-/}" -print0 | sort -z | xargs -0 -r "$tool" -- ) >> "$rep" 2>/dev/null
        elif [ "$modo" = SEGMENTOS ]; then
            [ "${#segs[@]}" -gt 0 ] && "$tool" -- "${segs[@]}" >> "$rep" 2>/dev/null
        else
            "$tool" -- "$tgt" >> "$rep" 2>/dev/null
        fi
        n_h=$(( $(hash_contar "$rep") - antes ))
        if [ "$n_h" -ne "$n_f" ]; then
            printf '# INCOMPLETO: %s - %s archivos, %s hashes.\n' "$an" "$n_f" "$n_h" >> "$rep"
            incompleto="${incompleto:+$incompleto, }$an ($n_f archivos, $n_h hashes)"
        fi
        hechos="${hechos:+$hechos, }$an"
    done
    HE_REP=''
    seal_track "$rep"
    if [ -n "$incompleto" ]; then
        msg_err "Informe de hash INCOMPLETO: $incompleto." "Hash report INCOMPLETE: $incompleto."
        log_event "$label: informe de hash INCOMPLETO en $rep - $incompleto." "HASH_${algs// /+}" "INCOMPLETO"
        return 1
    fi
    msg_ok "Hash $hechos generado: $rep" "$hechos hash generated: $rep"
    log_event "Hash calculado - algoritmos: $hechos - $label: $rep ($n_f archivo/s por algoritmo)." "HASH_${algs// /+}" "EXITO"
    return 0
}

# mark_partial <carpeta> <nombre_base> <herramienta> <codigo> <origen> <tamano_origen>
# Testigo de adquisicion incompleta (equivalente de :ADQ_MARK_PARTIAL, RR-08): lista los
# archivos que dejo la herramienta con su tamano. NO renombra ni toca la imagen.
mark_partial() {
    local dir="$1" base="$2" w f any=0
    w="$dir/${base}_PARCIAL_$(utcnow COMPACT).txt"
    for f in "$dir/$base".* "$dir/$base"; do [ -e "$f" ] && any=1; done
    [ "$any" = 1 ] || return 0
    {
        printf 'ADQUISICION INCOMPLETA - estos archivos NO son una imagen completa del origen.\n'
        printf 'Herramienta: %s - codigo de salida: %s - testigo creado: %s UTC\n' "$3" "$4" "$(utcnow COMPACT)"
        printf 'Origen: %s - tamano del origen informado: %s bytes\n' "$5" "$6"
        printf 'Archivos que dejo la herramienta en ese momento, sin renombrar ni modificar:\n'
        for f in "$dir/$base".* "$dir/$base"; do
            [ -f "$f" ] && [ "$f" != "$w" ] && case "$f" in *_PARCIAL_*.txt) ;; *) printf '  %s - %s bytes\n' "$(basename "$f")" "$(stat -c %s -- "$f")" ;; esac
            [ -d "$f" ] && printf '  %s/ - carpeta con %s archivos\n' "$(basename "$f")" "$(find "$f" -type f 2>/dev/null | wc -l)"
        done
        printf 'Si despues se repitio la adquisicion en esta carpeta, el diario Forensic_Journal.log\n'
        printf 'indica que intento termino bien. El motivo del fallo esta en el log de la herramienta.\n'
    } > "$w"
    seal_track "$w"
    msg_warn "Adquisición incompleta: testigo $w" "Incomplete acquisition: witness $w"
    log_event "Adquisicion INCOMPLETA de $5 con $3 (codigo $4): testigo $w. Los archivos no se renombran ni se modifican."
}

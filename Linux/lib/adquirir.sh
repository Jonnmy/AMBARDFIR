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
    command -v -- "$n" 2>/dev/null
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
    local t0 u0 u1 rc cpid amb_int=0 aborted=0 cmdtxt
    cmdtxt="$(printf '%q ' "$@")"
    t0="$(epoch)"; u0="$(utcnow)"
    printf '%s[*] %s: %s%s\n' "$C_TITLE" "$label" "$cmdtxt" "$C_RESET"
    msg_info "CTRL+C no interrumpe la herramienta: pide confirmación antes de abortar." "CTRL+C does not interrupt the tool: it asks for confirmation before aborting."
    # Al terminar se restaura el manejador de CTRL+C de la sesion, que main deja en
    # AMB_INT_TRAP. No se lee con "$(trap -p INT)": que un subshell muestre los manejadores
    # del padre depende de la version de bash, y si falla la sesion perderia su manejador.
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
    if [ -n "${AMB_INT_TRAP:-}" ]; then trap -- "$AMB_INT_TRAP" INT; else trap - INT; fi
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
# Forensic_Journal.log, que sigue creciendo (lo cubren los sellos).
# Algoritmos EXCLUYENTES, SHA-256 por defecto (Enter). La eleccion se reutiliza dentro
# de la misma operacion (HE_MODO; el llamador lo vacia al empezar).
# El informe dice que acredita y que no; si el numero de hashes no coincide con el de
# archivos, se marca INCOMPLETO.
# ---------------------------------------------------------------------------
# shellcheck disable=SC2034  # ACQ_* y HE_REP los leen amb_cierre_senal/amb_ctrl_c (ambardfir.sh)
hash_evidence() {
    local tgt="$1" modo="$2" rep="$3" label="$4" estado="${5:-}" r tool n_f n_h alg exj=''
    local -a segs=()
    echo
    if [ -z "${HE_MODO:-}" ]; then
        titulo "HASH DE LA EVIDENCIA" "EVIDENCE HASH"
        [ "$estado" = "PARCIAL" ] && msg_warn "La adquisición NO se completó. Se hashea solo lo que sí se copió." "The acquisition did NOT complete. Only what was copied is hashed."
        [ "$estado" = "NOVERIF" ] && msg_warn "NO se pudo comprobar cuánto recogió la herramienta. Se hashea el resultado tal cual." "Could not check how much the tool collected. The result is hashed as is."
        printf '  [1] MD5\n  [2] SHA-1\n  [3] SHA-256  %s\n  [4] %s\n' "$(T '(recomendado, por defecto)' '(recommended, default)')" "$(T 'No - la evidencia queda SIN hash' 'No - the evidence stays WITHOUT hash')"
        while :; do
            preguntar r "Seleccione una opción [3]: " "Select an option [3]: " 3
            case "$r" in 1) HE_MODO=MD5 ;; 2) HE_MODO=SHA1 ;; 3) HE_MODO=SHA256 ;; 4) HE_MODO=NINGUNO ;; *) continue ;; esac
            break
        done
        [ "$HE_MODO" = MD5 ] || [ "$HE_MODO" = SHA1 ] && log_event "Hash con $HE_MODO elegido por el operador: algoritmo con colisiones practicas demostradas; solo por interoperabilidad."
    fi
    if [ "$HE_MODO" = NINGUNO ]; then
        msg_warn "La evidencia queda SIN hash por decisión del operador." "The evidence stays WITHOUT hash by operator decision."
        log_event "$label: el operador decidio NO hashear $tgt. No se puede afirmar su integridad." "HASH" "OMITIDO"
        return 0
    fi
    case "$HE_MODO" in MD5) tool=md5sum ;; SHA1) tool=sha1sum ;; *) tool=sha256sum ;; esac
    alg="$HE_MODO"; tool="$(tool_path "$tool")"
    if [ -z "$tool" ]; then
        msg_err "No hay motor de hash $alg disponible." "No $alg hash engine available."
        log_event "$label: no hay motor de hash $alg; $tgt queda SIN hash." "HASH" "ERROR"; return 1
    fi
    msg_info "Calculando hash $alg de la evidencia... Esto puede tardar." "Computing $alg hash of the evidence... This may take a while."
    {
        printf '# Hash %s - motor: %s (%s) - %s\n' "$alg" "$tool" "$(tool_origin "$tool")" "$label"
        printf '# Objetivo: %s   Modo: %s\n' "$tgt" "$modo"
        printf '# Generado UTC: %s  Host: %s  Operador: %s\n' "$(utcnow)" "$(amb_host)" "$(amb_account)"
        [ "$estado" = "PARCIAL" ] && printf '# ESTADO: ADQUISICION PARCIAL - estos hashes acreditan estos archivos, NO que el conjunto este completo.\n'
        [ "$estado" = "NOVERIF" ] && printf '# ESTADO: COMPLETITUD NO VERIFICADA - no se pudo medir cuanto recogio la herramienta.\n'
        printf '# Alcance: hash del artefacto YA PRODUCIDO. No acredita coincidencia con ninguna fuente.\n'
    } > "$rep"
    # Informe en curso: si llega una senal (CTRL+C, TERM) a mitad, se marca INCOMPLETO.
    HE_REP="$rep"
    if [ "$modo" = DIR ]; then
        if [ -n "${EVID_DIR:-}" ] && [ "$tgt" = "$EVID_DIR" ]; then
            exj=./Forensic_Journal.log
            printf '# Excluido: Forensic_Journal.log (diario que sigue creciendo; lo cubren los sellos).\n' >> "$rep"
        fi
        n_f="$(cd -- "$tgt" 2>/dev/null && find . -type f ! -name "$(basename "$rep")" ! -path "${exj:-/}" 2>/dev/null | wc -l)"
        ( cd -- "$tgt" && find . -type f ! -name "$(basename "$rep")" ! -path "${exj:-/}" -print0 | sort -z | xargs -0 -r "$tool" -- ) >> "$rep" 2>/dev/null
        n_h="$(grep -c '^[0-9a-f]\{32,\} ' "$rep")"
    elif [ "$modo" = SEGMENTOS ]; then
        for r in "$tgt".[E-Z][0-9A-Z][0-9A-Z]; do [ -f "$r" ] && segs+=("$r"); done
        n_f="${#segs[@]}"; [ "$n_f" -gt 0 ] || n_f=1
        printf '# Segmentos de la imagen: %s\n' "${#segs[@]}" >> "$rep"
        [ "${#segs[@]}" -gt 0 ] && "$tool" -- "${segs[@]}" >> "$rep" 2>/dev/null
        n_h="$(grep -c '^[0-9a-f]\{32,\} ' "$rep")"
    else
        n_f=1; "$tool" -- "$tgt" >> "$rep" 2>/dev/null; n_h="$(grep -c '^[0-9a-f]\{32,\} ' "$rep")"
    fi
    HE_REP=''
    seal_track "$rep"
    if [ "$n_h" -ne "$n_f" ]; then
        printf '# INCOMPLETO: %s archivos, %s hashes.\n' "$n_f" "$n_h" >> "$rep"
        msg_err "Informe de hash INCOMPLETO: $n_f archivos, $n_h hashes." "Hash report INCOMPLETE: $n_f files, $n_h hashes."
        log_event "$label: informe de hash INCOMPLETO ($n_f archivos, $n_h hashes) en $rep." "HASH_$alg" "INCOMPLETO"
        return 1
    fi
    msg_ok "Hash $alg generado: $rep" "$alg hash generated: $rep"
    log_event "Hash $alg calculado ($tool) - $label: $rep ($n_h hash/es)." "HASH_$alg" "EXITO"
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

# shellcheck shell=bash
# AMBARDFIR Linux - Modulo 3: discos.
#  1. Imagen fisica de un dispositivo de bloque: dc3dd / dcfldd / dd (RAW) o ewfacquire (E01).
#     Equivalente de FTK Imager CLI / ewfacquire en Windows.
#  2. Copia logica de una carpeta (rsync, o tar si no hay rsync).
#  3. Comprobacion de cifrado (LUKS, BitLocker, FileVault/APFS) antes de apagar.
# En WSL los /dev/sdX son los discos virtuales de la VM de WSL, no los discos del equipo:
# un disco fisico del anfitrion solo es visible tras "wsl --mount" desde Windows.

discos_listar() {
    lsblk -po NAME,SIZE,TYPE,RO,FSTYPE,MOUNTPOINT,MODEL 2>/dev/null || ls -l /dev/sd* /dev/nvme* /dev/vd* 2>/dev/null
}

# Particiones montadas del disco que contiene <dev> (vacio = no hay ninguna).
discos_montadas() {
    local d x l=()
    # disk_of_dev devuelve los NOMBRES de lsblk (loop0, sdb; varios si es LVM/md sobre
    # varios discos): lsblk necesita la ruta /dev/.
    d="$(disk_of_dev "$1")"
    for x in $d; do [ -b "/dev/$x" ] && l+=("/dev/$x"); done
    [ "${#l[@]}" -gt 0 ] || l=("$1")
    lsblk -nrpo NAME,MOUNTPOINT "${l[@]}" 2>/dev/null | awk '$2 != "" {print $1" -> "$2}' | sort -u
}

# SHA-256 que la herramienta calculo al leer, segun su log, o vacio. dc3dd escribe "<64 hex> (sha256)"
# y dcfldd "Total (sha256): <64 hex>": se exige esa forma, porque la linea de ordenes del log puede
# llevar otra cadena de 64 hex en la ruta.
discos_hash_log() {
    [ -f "$1" ] || return 0
    sed -nE -e 's/^[[:space:]]*([0-9A-Fa-f]{64}) \(sha256\).*$/\1/p' -e 's/^.*\(sha256\):[[:space:]]*([0-9A-Fa-f]{64}).*$/\1/p' -- "$1" | tail -n1 | tr 'A-F' 'a-f'
}
# discos_sectores_malos <log> -> sectores que dc3dd o ewfacquire no pudieron leer y dejaron A CERO en
# la imagen (vacio = ninguno). Las dos terminan con codigo 0 en ese caso: solo lo dice su log.
# ewfacquire los agrupa en tramos ("at sector(s): A - B number: N"); si la seccion existe pero no se
# entiende, se devuelve "?" en vez de callarlo.
discos_sectores_malos() {
    [ -f "$1" ] || return 0
    awk '/bad sectors? replaced/ && $1 ~ /^[0-9]+$/ { n += $1 }
        /^Errors reading device/ { e = 1 }
        e && /at sector\(s\):/ && match($0, /number: [0-9]+/) { n += substr($0, RSTART + 8, RLENGTH - 8) }
        END { if (n > 0) print n; else if (e) print "?" }' "$1"
}

# discos_releer <origen> <imagen> <RAW|E01> <herramienta> <estatico 0|1> <hash_imagen|""> <carpeta> <base> <tamano>
# Verificacion por RELECTURA del origen completo (SHA-256) frente a la imagen.
#  - dd (F-11): automatica; es la UNICA verificacion de dd (no calcula hash al vuelo).
#  - dc3dd, dcfldd, ewfacquire (S-04): se pregunta con SI por defecto (Enter).
#  - Origen en vivo (particiones montadas) y escribible: la relectura no puede coincidir; no se
#    hace y se declara "transferencia no verificable".
# En E01 el hash de la imagen es el SHA-256 de los datos guardado en el E01 (salida de ewfverify
# -d sha256 o, en su defecto, de ewfinfo). Devuelve 0 coincide, 1 NO coincide (testigo de
# parcial), 2 no verificada (en vivo, omitida, interrumpida o sin hash de la imagen). Un hash que no
# termina (CTRL+C, error de lectura) es "no verificada", nunca "no coincide".
# Deja en DR_NOTA la linea para el informe de hash.
discos_releer() {
    local src="$1" out="$2" fmt="$3" tool="$4" estatico="$5" himg="$6" dir="$7" base="$8" size="$9" hsrc f
    DR_NOTA=''
    if [ "$estatico" != 1 ]; then
        msg_warn "Origen en vivo y escribible: la relectura no puede coincidir. Transferencia NO verificable por relectura." "Live, writable source: a re-read cannot match. Transfer NOT verifiable by re-reading."
        log_event "Verificacion por relectura de $src NO aplicable: origen en VIVO (particiones montadas) y escribible (blockdev --getro = 0). Transferencia no verificable." "Verificacion" "NO_VERIFICADO"
        DR_NOTA="# RELECTURA DEL ORIGEN: NO APLICABLE - origen en vivo y escribible; no se releyo."
        return 2
    fi
    if [ "$tool" = dd ]; then
        msg_info "dd no calcula hash al leer: se relee el origen completo para verificar la imagen." "dd computes no hash while reading: the whole source is re-read to verify the image."
    elif ! confirmar_si "¿Verificar releyendo el origen completo (SHA-256)? Tarda lo mismo que la adquisición." "Verify by re-reading the whole source (SHA-256)? Takes as long as the acquisition."; then
        log_event "Verificacion por relectura de $src OMITIDA por el operador (origen estatico; la opcion por defecto era releer)." "Verificacion" "OMITIDO"
        DR_NOTA="# RELECTURA DEL ORIGEN: OMITIDA por el operador. Esta imagen no se ha contrastado con el origen releido."
        return 2
    fi
    if [ "$fmt" = E01 ]; then
        for f in "$dir/${base}_ewfverify.txt" "$dir/${base}_ewfinfo.txt"; do
            [ -z "$himg" ] && [ -f "$f" ] && himg="$(grep -i 'sha256' -- "$f" | grep -oiE '\b[0-9a-f]{64}\b' | head -n1 | tr 'A-F' 'a-f')"
        done
        if [ -z "$himg" ]; then
            msg_warn "No hay SHA-256 de la imagen E01 (ewfverify/ewfinfo) con que comparar la relectura." "No E01 image SHA-256 (ewfverify/ewfinfo) to compare the re-read with."
            log_event "Verificacion por relectura de $src no realizada: no se obtuvo el SHA-256 guardado en $out (ni ewfverify ni ewfinfo lo informaron)." "Verificacion" "NO_VERIFICADO"
            DR_NOTA="# ESTADO: RELECTURA NO REALIZADA - no se obtuvo el SHA-256 de la imagen E01."
            return 2
        fi
    fi
    [ -n "$himg" ] || himg="$(sha256_de "$out")"
    if [ -z "$himg" ]; then
        msg_err "No se pudo calcular el SHA-256 de la imagen (error de lectura o interrumpido): queda SIN verificar." "The image SHA-256 could not be computed (read error or interrupted): it remains UNVERIFIED."
        log_event "Verificacion por relectura de $src no realizada: el SHA-256 de la imagen $out no termino (error de lectura o interrumpido)." "Verificacion" "NO_VERIFICADO"
        DR_NOTA="# ESTADO: NO VERIFICADO - el SHA-256 de la imagen no termino."
        return 2
    fi
    msg_info "Releyendo el origen $src (SHA-256)..." "Re-reading the source $src (SHA-256)..."
    hsrc="$(sha256_de "$src")"
    if [ -z "$hsrc" ]; then
        msg_err "La relectura del origen no terminó (error de lectura o interrumpida)." "The source re-read did not finish (read error or interrupted)."
        log_event "Verificacion por relectura de $src FALLIDA o interrumpida: sin hash del origen. Imagen $out NO verificada." "Verificacion" "NO_VERIFICADO"
        DR_NOTA="# ESTADO: NO VERIFICADO - la relectura del origen no termino."
        return 2
    fi
    if [ "$hsrc" = "$himg" ]; then
        msg_ok "Relectura del origen: COINCIDE ($hsrc)." "Source re-read: MATCH ($hsrc)."
        log_event "Verificacion por relectura de $src: SHA-256 COINCIDE con la imagen $out ($hsrc)." "Verificacion" "EXITO"
        DR_NOTA="# VERIFICADO: la relectura del origen $src da el mismo SHA-256 que la imagen ($hsrc)."
        return 0
    fi
    msg_err "Relectura del origen: NO coincide (origen $hsrc, imagen $himg)." "Source re-read: NO match (source $hsrc, image $himg)."
    log_event "Verificacion por relectura de $src: NO COINCIDE (origen $hsrc, imagen $himg)." "Verificacion" "ERROR"
    mark_partial "$dir" "$base" "$tool" "0, pero la relectura del origen no coincide con la imagen" "$src" "$size"
    DR_NOTA="# ESTADO: NO VERIFICADO - la relectura del origen ($hsrc) NO coincide con la imagen ($himg)."
    return 1
}

discos_imagen() {
    local src op tool bin dest base out size mont vivo=0 ro rc tlog ver fmt img hsrc himg='' r estado='' htgt hmodo estatico=0 rr malos='' contraste=0
    requiere_root || return 0
    titulo "IMAGEN FISICA DE DISCO" "PHYSICAL DISK IMAGE"
    if grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null; then
        msg_warn "WSL: /dev/sdX son los discos virtuales de WSL. Para un disco del equipo use antes 'wsl --mount <disco> --bare' en Windows." "WSL: /dev/sdX are WSL virtual disks. For a host disk run 'wsl --mount <disk> --bare' in Windows first."
    fi
    discos_listar; echo
    while :; do
        preguntar src "Dispositivo de origen (p. ej. /dev/sdb, /dev/loop0; 0=volver): " "Source device (e.g. /dev/sdb, /dev/loop0; 0=back): "
        [ "$src" = 0 ] || [ -z "$src" ] && return 0
        [ -b "$src" ] && break
        msg_err "$src no es un dispositivo de bloque." "$src is not a block device."
        [ -n "${AMB_EOF:-}" ] && return 0
    done
    size="$(dev_bytes "$src")"
    mont="$(discos_montadas "$src")"
    if [ -n "$mont" ]; then
        vivo=1
        msg_warn "El disco de $src tiene particiones MONTADAS (adquisición en VIVO):" "The disk of $src has MOUNTED partitions (LIVE acquisition):"
        printf '%s\n' "$mont"
        msg_warn "La imagen no será una instantánea consistente y no podrá reproducirse su hash." "The image will not be a consistent snapshot and its hash cannot be reproduced."
        if ! confirmar "¿Continuar con una adquisición en vivo?" "Continue with a live acquisition?"; then
            log_event "Imagen de $src: el disco tiene particiones montadas (adquisicion en VIVO) [$(printf '%s' "$mont" | tr '\n' ';')]. El operador NO continuo."
            return 0
        fi
        log_event "Imagen de $src en VIVO: particiones montadas [$(printf '%s' "$mont" | tr '\n' ';')]. La imagen no es una instantanea consistente; su hash no podra reproducirse releyendo el origen."
    fi
    ro="$(blockdev --getro "$src" 2>/dev/null)"
    # Origen ESTATICO (se puede verificar releyendolo): sin particiones montadas o en solo lectura.
    { [ "$vivo" = 0 ] || [ "$ro" = 1 ]; } && estatico=1
    [ "$ro" = 1 ] && log_event "Origen $src en SOLO LECTURA (blockdev --getro = 1) durante la adquisicion." || log_event "Origen $src NO esta en solo lectura por software (blockdev --getro = 0). Se recomienda bloqueador fisico o la opcion 7 antes de montar nada."
    printf '1. dc3dd %s\n2. dcfldd\n3. dd %s\n4. ewfacquire (E01) %s\n0. %s\n' \
        "$(T '(recomendado: hash al vuelo y registro de sectores defectuosos)' '(recommended: on-the-fly hash, bad-sector log)')" \
        "$(T '(se detiene en el primer error de lectura)' '(stops at the first read error)')" \
        "$(T '(formato EnCase con metadatos del caso)' '(EnCase format with case metadata)')" "$(T 'Volver' 'Back')"
    preguntar op "Herramienta [1]: " "Tool [1]: " 1
    case "$op" in 1) tool=dc3dd ;; 2) tool=dcfldd ;; 3) tool='dd' ;; 4) tool=ewfacquire ;; *) return 0 ;; esac
    bin="$(tool_path "$tool")"
    if [ -z "$bin" ]; then
        msg_err "$tool no está disponible." "$tool is not available."
        log_event "Imagen de disco: $tool no disponible."; pausa; return 0
    fi
    ver="$(tool_version "$bin")"
    while :; do
        pedir_destino dest "$DEFAULT_DEST" "Imagen de disco" BLOQUEAR "$src" || return 0
        check_free_space "$dest" "$size" "Imagen de disco" && break
        [ -n "${AMB_EOF:-}" ] && return 0
    done
    abrir_evidencia "$dest" "Discos" || return 0
    if [ "$tool" = ewfacquire ]; then fmt=E01; else fmt='dd'; fi
    base="$(sanitize_name "$(basename "$src")")"
    while :; do
        img="$(prefijo_unico "$EVID_DIR" "$base").$fmt"
        preguntar img "Nombre de la imagen [$img]: " "Image name [$img]: " "$img"
        img="$(sanitize_filename "$img")"
        case "$img" in *.*) ;; *) img="$img.$fmt" ;; esac
        # El nombre base tiene que estar libre para TODO el grupo (imagen, segmentos, logs, informes).
        if [ "$(prefijo_unico "$EVID_DIR" "${img%.*}")" != "${img%.*}" ]; then
            msg_err "Ya existe una imagen con ese nombre: no se sobrescribe." "An image with that name already exists: it is not overwritten."
            [ -n "${AMB_EOF:-}" ] && return 0; continue
        fi
        break
    done
    base="${img%.*}"; out="$EVID_DIR/$img"; tlog="$EVID_DIR/${base}_${tool}.log"
    {
        printf 'Origen: %s\nTamano (blockdev --getsize64): %s bytes\n' "$src" "$size"
        lsblk -po NAME,SIZE,TYPE,FSTYPE,UUID,MODEL,SERIAL -- "$src" 2>/dev/null
        printf 'Solo lectura: %s\nEn vivo: %s\n' "$(blockdev --getro "$src" 2>/dev/null)" "$vivo"
    } > "$EVID_DIR/${base}_origen.txt"; seal_track "$EVID_DIR/${base}_origen.txt"
    case "$tool" in
        dc3dd)  acquire "Imagen_dc3dd" "$ver" "-" -- "$bin" "if=$src" "of=$out" hash=sha256 "log=$tlog"; rc=$? ;;
        dcfldd) acquire "Imagen_dcfldd" "$ver" "$tlog" -- "$bin" "if=$src" "of=$out" bs=1M hash=sha256 "hashlog=$tlog.hash"; rc=$?
                [ -f "$tlog.hash" ] && cat -- "$tlog.hash" >> "$tlog" && rm -f -- "$tlog.hash" ;;
        dd)     log_event "dd se ejecuta SIN conv=noerror,sync: se detiene en el PRIMER error de lectura (no rellena con ceros ni desalinea la imagen). Una imagen mas corta que el origen queda PARCIAL."
                acquire "Imagen_dd" "$ver" "$tlog" -- "$bin" "if=$src" "of=$out" bs=1M conv=fsync status=progress; rc=$? ;;
        ewfacquire)
            out="$EVID_DIR/$base.E01"
            acquire "Imagen_ewfacquire" "$ver" "-" -- "$bin" -u -t "$EVID_DIR/$base" -f encase6 -c deflate:fast -d sha256 \
                -C "${FORENSIC_CASE:-SIN_DATO}" -E "${FORENSIC_EVID:-SIN_DATO}" -e "${FORENSIC_EXAMINER:-SIN_DATO}" \
                -D "Imagen de $src" -N "AMBARDFIR Linux $(utcnow)" -l "$tlog" "$src"; rc=$? ;;
    esac
    [ -f "$tlog" ] && seal_track "$tlog"
    if [ "$rc" -eq 2 ] && [ "${ACQ_ABORTED:-0}" = 1 ]; then
        mark_partial "$EVID_DIR" "$base" "$tool" "$rc" "$src" "$size"
        pausa; cerrar_evidencia "Imagen de disco abortada"; return 0
    fi
    if [ ! -s "$out" ]; then
        msg_err "No se generó la imagen $out (código $rc)." "Image $out was not created (code $rc)."
        log_event "Imagen de $src con $tool FALLIDA: no existe $out (codigo $rc)." "Imagen_disco" "ERROR"
        pausa; cerrar_evidencia "Imagen de disco fallida"; return 0
    fi
    # Comprobacion de tamano (RAW) o verificacion interna (E01). El codigo 0 no basta.
    if [ "$fmt" = dd ]; then
        r="$(stat -c %s -- "$out")"
        if [ "$r" != "$size" ]; then
            msg_err "Tamaño de la imagen ($r) distinto del origen ($size)." "Image size ($r) differs from the source ($size)."
            log_event "Imagen $out: $r bytes frente a $size del origen. Imagen INCOMPLETA o con relleno." "Imagen_disco" "PARCIAL"
            [ "$tool" = dd ] && log_event "dd se detuvo en el primer error de lectura o escritura (codigo $rc) tras copiar $r de $size bytes: sin conv=noerror no sigue leyendo. Para un disco danado use dc3dd o ewfacquire."
            [ "$rc" -eq 0 ] && rc=1
        else
            log_event "Imagen $out: tamano identico al origen ($size bytes)."
        fi
    else
        r="$(tool_path ewfverify)"
        if [ -n "$r" ]; then
            acquire "Verificar_E01" "$(tool_version "$r")" "-" -- sh -c '"$1" -q -d sha256 "$2" > "$3" 2>&1' sh "$r" "$out" "$EVID_DIR/${base}_ewfverify.txt"
            if [ $? -eq 0 ]; then contraste=1
            elif [ "${ACQ_ABORTED:-0}" = 1 ]; then
                # Abortar la verificacion no hace mala la imagen: queda sin verificar.
                estado=NOVERIF
                msg_warn "Verificación con ewfverify abortada: la imagen E01 NO se ha verificado." "ewfverify check aborted: the E01 image has NOT been verified."
                log_event "ewfverify abortado por el operador: la imagen $out NO se ha verificado." "Verificar_E01" "NO_VERIFICADO"
            else
                [ "$rc" -eq 0 ] && rc=1; log_event "ewfverify NO valida $out." "Imagen_disco" "ERROR"
            fi
            seal_track "$EVID_DIR/${base}_ewfverify.txt"
        else
            # Sin ewfverify la imagen E01 no se valida: se dice y queda en el diario.
            estado=NOVERIF
            msg_warn "ewfverify no está disponible: la imagen E01 NO se ha verificado." "ewfverify is not available: the E01 image has NOT been verified."
            log_event "ewfverify no disponible: la imagen $out NO se ha verificado (sumas internas del E01 sin comprobar)." "Verificar_E01" "NO_VERIFICADO"
        fi
        r="$(tool_path ewfinfo)"
        if [ -n "$r" ]; then
            acquire "Info_E01" "$(tool_version "$r")" "-" -- sh -c '"$1" "$2" > "$3" 2>&1' sh "$r" "$out" "$EVID_DIR/${base}_ewfinfo.txt"
            seal_track "$EVID_DIR/${base}_ewfinfo.txt"
        fi
    fi
    # Sectores ilegibles: la imagen tiene el tamano del origen y la herramienta devuelve 0, pero ahi hay
    # ceros y no datos. No es una imagen completa.
    case "$tool" in dc3dd|ewfacquire) malos="$(discos_sectores_malos "$tlog")" ;; esac
    if [ -n "$malos" ]; then
        msg_err "$tool no pudo leer $malos sectores del origen y los dejó a CERO en la imagen: revise $tlog." "$tool could not read $malos source sectors and left them as ZEROS in the image: check $tlog."
        [ "$tool" = ewfacquire ] && msg_info "ewfacquire pone a cero el bloque entero que contiene el sector ilegible; dc3dd solo pierde los sectores ilegibles." "ewfacquire zeroes the whole block holding the unreadable sector; dc3dd only loses the unreadable sectors."
        log_event "$tool: $malos sectores del origen ilegibles, a CERO en $out (ver $tlog). La imagen NO reproduce el origen en esos sectores." "Imagen_disco" "PARCIAL"
    fi
    # E01: se hashean TODOS los segmentos (.E01, .E02 ... .EAA ...), no solo el primero.
    if [ "$fmt" = E01 ]; then htgt="$EVID_DIR/$base"; hmodo=SEGMENTOS; else htgt="$out"; hmodo=FILE; fi
    if [ "$rc" -ne 0 ]; then
        mark_partial "$EVID_DIR" "$base" "$tool" "$rc" "$src" "$size"
        hash_evidence "$htgt" "$hmodo" "$out.hash.txt" "Imagen_disco" PARCIAL
        pausa; cerrar_evidencia "Imagen de disco incompleta"; return 0
    fi
    # Contraste con el hash del ORIGEN calculado por la propia herramienta durante la lectura.
    # Va ANTES de dar la imagen por buena: si no coincide, no es una imagen completada.
    if [ "$fmt" = dd ] && [ "$tool" != dd ]; then
        hsrc="$(discos_hash_log "$tlog")"
        if ! es_sha256 "$hsrc"; then
            log_event "Verificacion: el log de $tool ($tlog) no trae el SHA-256 de lo leido; no se puede contrastar con la imagen." "Verificacion" "NO_VERIFICADO"
        else
            himg="$(sha256_de "$out")"
            if [ -z "$himg" ]; then
                # Sin hash de la imagen no hay nada que comparar: no es "no coincide".
                msg_warn "El SHA-256 de la imagen no terminó (interrumpido o error de lectura): el contraste con $tool queda SIN hacer." "The image SHA-256 did not finish (interrupted or read error): the check against $tool was NOT done."
                log_event "Verificacion: el SHA-256 de la imagen $out no termino (interrumpido o error de lectura); no se contrasto con el de $tool ($hsrc)." "Verificacion" "NO_VERIFICADO"
            elif [ "$hsrc" = "$himg" ]; then
                contraste=1
                msg_ok "SHA-256 de lo leído por $tool = SHA-256 de la imagen." "SHA-256 of the data read by $tool = image SHA-256."
                log_event "Verificacion: el SHA-256 que calculo $tool durante la lectura COINCIDE con la imagen ($himg)${malos:+, con los $malos sectores ilegibles ya a cero}." "Verificacion" "EXITO"
            else
                estado=NOVERIF
                msg_err "El SHA-256 del origen ($hsrc) NO coincide con el de la imagen ($himg)." "Source SHA-256 ($hsrc) does NOT match the image ($himg)."
                log_event "Verificacion: SHA-256 del origen ($hsrc, $tool) NO COINCIDE con la imagen ($himg)." "Verificacion" "ERROR"
                mark_partial "$EVID_DIR" "$base" "$tool" "0, pero el hash del origen no coincide con la imagen" "$src" "$size"
            fi
        fi
    fi
    # Relectura del origen ANTES de dar la imagen por completada (F-11 en dd, S-04 en el resto).
    # Si el contraste anterior ya fallo (estado NOVERIF), el testigo de parcial ya existe. Con sectores
    # ilegibles releer no sirve: la relectura se pararia en el primero.
    DR_NOTA=''
    if [ -n "$malos" ]; then
        mark_partial "$EVID_DIR" "$base" "$tool" "0, con $malos sectores ilegibles del origen a cero" "$src" "$size"
        [ "$estado" = NOVERIF ] || estado=PARCIAL
        DR_NOTA="# ESTADO: PARCIAL - $malos sectores del origen no se pudieron leer y estan a cero en la imagen; no se releyo el origen."
    elif [ "$estado" != NOVERIF ]; then
        discos_releer "$src" "$out" "$fmt" "$tool" "$estatico" "$himg" "$EVID_DIR" "$base" "$size"; rr=$?
        # Sin relectura coincidente solo vale el contraste ya hecho (hash de la herramienta o ewfverify);
        # dd no tiene ninguno.
        { [ "$rr" = 1 ] || { [ "$rr" = 2 ] && [ "$contraste" = 0 ]; }; } && estado=NOVERIF
    fi
    if [ -z "$estado" ]; then
        msg_ok "Imagen completada: $out" "Image completed: $out"
    elif [ "$estado" = PARCIAL ]; then
        msg_warn "Imagen generada con sectores ilegibles, NO es una copia completa del origen: $out" "Image created with unreadable sectors, NOT a complete copy of the source: $out"
    else
        msg_warn "Imagen generada pero NO verificada: $out" "Image created but NOT verified: $out"
    fi
    hash_evidence "$htgt" "$hmodo" "$out.hash.txt" "Imagen_disco" ${estado:+"$estado"}
    if [ -n "$DR_NOTA" ] && [ -f "$out.hash.txt" ]; then
        printf '%s\n' "$DR_NOTA" >> "$out.hash.txt"; seal_track "$out.hash.txt"
    fi
    pausa
    cerrar_evidencia "Imagen de disco"
}

# --- Copia logica verificada archivo a archivo --------------------------------------------
# Listas "ruta_relativa<TAB>bytes<TAB>sha256" (una linea por archivo regular, orden C). La ruta
# admite CUALQUIER nombre (find -print0, lectura NUL) y se escribe en una sola linea con
# \\ \t \n \r escapados. Un archivo que no se puede leer lleva ILEGIBLE en lugar del hash.
# discos_ruta_esc <variable> <ruta>
discos_ruta_esc() {
    local __s="$2"
    __s="${__s//\\/\\\\}"; __s="${__s//$'\t'/\\t}"; __s="${__s//$'\n'/\\n}"; __s="${__s//$'\r'/\\r}"
    printf -v "$1" '%s' "$__s"
}
# discos_lista_sha256 <carpeta>: lista de los archivos regulares de la carpeta. Devuelve distinto de 0
# si no se recorrio entera (CTRL+C, carpeta ilegible): una lista cortada no sirve para comparar.
discos_lista_sha256() {
    local dir="$1" motor sz p e h
    local -a ps
    motor="$(tool_path sha256sum)"
    find "$dir" -type f -printf '%s\0%P\0' 2>/dev/null | while IFS= read -r -d '' sz && IFS= read -r -d '' p; do
        if h="$({ "$motor" < "$dir/$p"; } 2>/dev/null)" && [ -n "$h" ]; then h="${h%% *}"; else h=ILEGIBLE; fi
        discos_ruta_esc e "$p"
        printf '%s\t%s\t%s\n' "$e" "$sz" "$h"
    done | LC_ALL=C sort
    ps=("${PIPESTATUS[@]}")
    [ "${ps[0]}" -eq 0 ] && [ "${ps[1]}" -eq 0 ] && [ "${ps[2]}" -eq 0 ]
}
# discos_lista_tar <archivo.tar>: la misma lista del CONTENIDO del tar. tar --to-command pasa
# cada archivo regular a una orden sin extraer nada a disco; la orden va en una variable de
# entorno (dash, /bin/sh de Debian, descarta las funciones exportadas de bash).
discos_lista_tar() {
    local -a ps
    AMB_SHA256="$(tool_path sha256sum)" AMB_TAR_SH="$(declare -f discos_ruta_esc)"'
        if h="$("$AMB_SHA256")" && [ -n "$h" ]; then h="${h%% *}"; else h=ILEGIBLE; fi
        discos_ruta_esc e "${TAR_FILENAME#./}"
        printf "%s\t%s\t%s\n" "$e" "$TAR_SIZE" "$h"' \
        "$(tool_path tar)" -xf "$1" --to-command='bash -c "$AMB_TAR_SH"' 2>/dev/null | LC_ALL=C sort
    ps=("${PIPESTATUS[@]}")
    [ "${ps[0]}" -eq 0 ] && [ "${ps[1]}" -eq 0 ]
}
# discos_comparar <lista_origen> <lista_copia> <informe>: compara por ruta, bytes y SHA-256,
# anade cada diferencia al informe e imprime "origen iguales distintos faltan sobran ilegibles".
discos_comparar() {
    LC_ALL=C awk -F'\t' -v rep="$3" '
        function dato() { return NF == 3 && ($3 == "ILEGIBLE" || ($3 ~ /^[0-9a-f]+$/ && length($3) == 64)) }
        FNR == NR { if (dato()) o[$1] = $2 "\t" $3; next }
        dato() { c[$1] = $2 "\t" $3 }
        END {
            for (p in o) {
                n++; split(o[p], x, "\t")
                if (x[2] == "ILEGIBLE") { il++; print "ILEGIBLE EN EL ORIGEN\t" p >> rep }
                else if (!(p in c)) { fa++; print "FALTA EN LA COPIA\t" p >> rep }
                else if (c[p] != o[p]) { di++; print "DISTINTO\t" p "\torigen " o[p] "\tcopia " c[p] >> rep }
                else ig++
            }
            for (p in c) if (!(p in o)) { so++; print "SOBRA EN LA COPIA\t" p >> rep }
            printf "%d %d %d %d %d %d\n", n, ig, di, fa, so, il
        }' "$1" "$2"
}

# shellcheck disable=SC2034  # HE_REP lo lee amb_cierre_senal (ambardfir.sh)
discos_copia_logica() {
    local src dest name out rc rs tool listado lo lc cmp cortada='' est tam n_o=0 ig=0 di=0 fa=0 so=0 il=0
    titulo "COPIA LÓGICA DE CARPETA" "LOGICAL FOLDER COPY"
    while :; do
        preguntar src "Carpeta de origen (0=volver): " "Source folder (0=back): "
        [ "$src" = 0 ] || [ -z "$src" ] && return 0
        [ -d "$src" ] && break
        msg_err "$src no es una carpeta." "$src is not a folder."
        [ -n "${AMB_EOF:-}" ] && return 0
    done
    src="$(realpath -- "$src")"
    while :; do
        pedir_destino dest "$DEFAULT_DEST" "Copia logica" AVISAR "$src" NO_DENTRO || return 0
        check_free_space "$dest" "$(du -sb -- "$src" 2>/dev/null | cut -f1)" "Copia logica" && break
        [ -n "${AMB_EOF:-}" ] && return 0
    done
    abrir_evidencia "$dest" "Copia_logica" || return 0
    # Nombre libre para todo el grupo (copia, listas, comparacion y logs).
    name="$(prefijo_unico "$EVID_DIR" "$(sanitize_name "$(basename "$src")")")"
    out="$EVID_DIR/$name"
    # Listado de metadatos del ORIGEN antes de copiar (las fechas de acceso pueden cambiar al leer).
    listado="$EVID_DIR/${name}_listado_origen.txt"
    {
        printf '# Listado del origen %s antes de copiar (UTC %s)\n' "$src" "$(utcnow)"
        printf '# permisos usuario grupo bytes mtime(UTC) ctime(UTC) atime(UTC) ruta\n'
        TZ=UTC find "$src" -printf '%M %u %g %s %TY-%Tm-%TdT%TT %CY-%Cm-%CdT%CT %AY-%Am-%AdT%AT %p\n' 2>&1
    } > "$listado"; seal_track "$listado"
    log_event "Copia logica de $src: leer los archivos puede actualizar su fecha de acceso (atime) segun las opciones de montaje (relatime/noatime). Las fechas previas quedan en $listado."
    # SHA-256 de cada archivo del ORIGEN antes de copiar: la copia se compara despues con esta lista.
    lo="$EVID_DIR/${name}_sha256_origen.txt"; lc="$EVID_DIR/${name}_sha256_copia.txt"; cmp="$EVID_DIR/${name}_comparacion.txt"
    msg_info "Calculando el SHA-256 de cada archivo del origen antes de copiar..." "Computing the SHA-256 of each source file before copying..."
    {
        printf '# SHA-256 de los archivos regulares del ORIGEN %s, ANTES de copiar (UTC %s)\n' "$src" "$(utcnow)"
        printf '# Formato: ruta_relativa<TAB>bytes<TAB>sha256 (ILEGIBLE si no se pudo leer; \\ \\t \\n \\r escapados en la ruta)\n'
    } > "$lo"
    HE_REP="$lo"; discos_lista_sha256 "$src" >> "$lo" || cortada=origen; HE_REP=''
    [ -n "$cortada" ] && printf '# INCOMPLETA: no se recorrio todo el origen (interrumpido, o carpetas que no se pudieron leer).\n' >> "$lo"
    seal_track "$lo"
    log_event "Copia logica de $src: SHA-256 de $(grep -c $'\t' -- "$lo") archivos regulares del origen calculado ANTES de copiar ($lo)."
    rs="$(tool_path rsync)"
    if [ -n "$rs" ]; then
        tool=rsync
        acquire "Copia_logica_rsync" "$(tool_version "$rs")" "$EVID_DIR/${name}_errores.log" -- "$rs" -rlptgoDHAX --numeric-ids "--log-file=$EVID_DIR/${name}_rsync.log" -- "$src/" "$out/"; rc=$?
        seal_track "$EVID_DIR/${name}_rsync.log"
    else
        # --hard-dereference: cada nombre de un enlace duro lleva su contenido (sin el, tar guarda
        # solo el primero y la comparacion por archivo no podria verificar los demas).
        tool=tar; out="$out.tar"
        acquire "Copia_logica_tar" "$(tool_version "$(tool_path tar)")" "$EVID_DIR/${name}_errores.log" -- "$(tool_path tar)" --numeric-owner --xattrs --acls --hard-dereference -cpf "$out" -C "$src" .; rc=$?
    fi
    [ -f "$EVID_DIR/${name}_errores.log" ] && seal_track "$EVID_DIR/${name}_errores.log"
    if [ "$rc" -eq 2 ] && [ "${ACQ_ABORTED:-0}" = 1 ]; then
        mark_partial "$EVID_DIR" "$name" "$tool" "$rc" "$src" "$(du -sb -- "$src" 2>/dev/null | cut -f1)"
        pausa; cerrar_evidencia "Copia logica abortada"; return 0
    fi
    if [ ! -e "$out" ]; then
        log_event "Copia logica de $src FALLIDA: no existe $out (codigo $rc)." "Copia_logica" "ERROR"
        pausa; cerrar_evidencia "Copia logica fallida"; return 0
    fi
    # SHA-256 de cada archivo de la COPIA y comparacion con el origen.
    msg_info "Calculando el SHA-256 de cada archivo de la copia y comparando con el origen..." "Computing the SHA-256 of each copied file and comparing with the source..."
    {
        printf '# SHA-256 de los archivos regulares de la COPIA %s, DESPUES de copiar (UTC %s)\n' "$out" "$(utcnow)"
        printf '# Formato: ruta_relativa<TAB>bytes<TAB>sha256 (ILEGIBLE si no se pudo leer; \\ \\t \\n \\r escapados en la ruta)\n'
    } > "$lc"
    HE_REP="$lc"
    if [ -d "$out" ]; then discos_lista_sha256 "$out" >> "$lc"; else discos_lista_tar "$out" >> "$lc"; fi
    if [ $? -ne 0 ]; then
        cortada="${cortada:+$cortada y }copia"
        printf '# INCOMPLETA: no se recorrio toda la copia (interrumpido o error de lectura).\n' >> "$lc"
    fi
    HE_REP=''
    seal_track "$lc"
    printf '# Comparacion por ruta, bytes y SHA-256: %s (origen) frente a %s (copia), UTC %s\n' "$lo" "$lc" "$(utcnow)" > "$cmp"
    read -r n_o ig di fa so il < <(discos_comparar "$lo" "$lc" "$cmp")
    printf '# Resultado: %s archivos en el origen; %s coinciden; %s distintos; %s faltan en la copia; %s sobran en la copia; %s ilegibles en el origen.\n' "$n_o" "$ig" "$di" "$fa" "$so" "$il" >> "$cmp"
    [ -n "$cortada" ] && printf '# SIN VERIFICAR: la lista SHA-256 de %s esta incompleta; el recuento de arriba no vale para todo el origen.\n' "$cortada" >> "$cmp"
    seal_track "$cmp"
    # COMPLETA solo con codigo 0, las dos listas enteras y TODOS los archivos del origen iguales en la
    # copia (y nada de mas).
    if [ "$rc" -eq 0 ] && [ -z "$cortada" ] && [ "$ig" -eq "$n_o" ] && [ $((di + fa + so + il)) -eq 0 ]; then
        [ "$n_o" -eq 0 ] && msg_warn "El origen no tiene ningún archivo regular: no hay contenido que verificar." "The source has no regular files: there is no content to verify."
        msg_ok "Copia COMPLETA y verificada: los $n_o archivos coinciden con el origen (SHA-256): $out" "Copy COMPLETE and verified: all $n_o files match the source (SHA-256): $out"
        log_event "Copia logica de $src COMPLETA: los $n_o archivos regulares del origen coinciden en ruta, tamano y SHA-256 con la copia $out ($cmp)." "Copia_logica" "COMPLETA"
        if [ -d "$out" ]; then hash_evidence "$out" DIR "$out.hash.txt" "Copia_logica"; else hash_evidence "$out" FILE "$out.hash.txt" "Copia_logica"; fi
    else
        # rsync 23/24 (tar 1/2): archivos no legibles o desaparecidos; o la copia no coincide con el origen.
        # Con una lista cortada, "faltan" y "sobran" pueden deberse solo al corte: si nada sale distinto,
        # la copia esta SIN VERIFICAR, no parcial.
        tam="$(du -sb -- "$src" 2>/dev/null | cut -f1)"
        if [ -n "$cortada" ] && [ "$rc" -eq 0 ] && [ $((di + il)) -eq 0 ]; then
            est=NOVERIF
            msg_err "La lista SHA-256 de $cortada quedó incompleta: la copia NO se ha podido verificar entera." "The SHA-256 list of $cortada is incomplete: the copy could NOT be fully verified."
            log_event "Copia logica de $src con $tool SIN VERIFICAR: la lista SHA-256 de $cortada quedo incompleta (interrumpida o con carpetas ilegibles). Coinciden $ig archivos; del resto no se puede decir nada. Detalle en $cmp." "Copia_logica" "NO_VERIFICADO"
            mark_partial "$EVID_DIR" "$name" "$tool" "0, pero la copia no se pudo verificar entera" "$src" "$tam"
        else
            est=PARCIAL
            [ "$rc" -ne 0 ] && msg_warn "$tool terminó con el código $rc. Revise ${name}_errores.log." "$tool exited with code $rc. Check ${name}_errores.log."
            msg_warn "Copia PARCIAL: $n_o archivos en el origen, $ig coinciden, $di distintos, $fa faltan, $so sobran, $il ilegibles. Detalle: $cmp" "PARTIAL copy: $n_o source files, $ig match, $di differ, $fa missing, $so extra, $il unreadable. Details: $cmp"
            log_event "Copia logica de $src con $tool PARCIAL (codigo $rc): $n_o archivos regulares en el origen; $ig coinciden, $di distintos, $fa faltan en la copia, $so sobran en la copia, $il ilegibles en el origen.${cortada:+ La lista SHA-256 de $cortada esta incompleta.} Detalle en $cmp." "Copia_logica" "PARCIAL"
            mark_partial "$EVID_DIR" "$name" "$tool" "$rc$([ "$rc" -eq 0 ] && printf ', pero la copia no coincide con el SHA-256 del origen')" "$src" "$tam"
        fi
        if [ -d "$out" ]; then hash_evidence "$out" DIR "$out.hash.txt" "Copia_logica" "$est"; else hash_evidence "$out" FILE "$out.hash.txt" "Copia_logica" "$est"; fi
    fi
    pausa
    cerrar_evidencia "Copia logica"
}

discos_cifrado() {
    local dest rep d t blk cs n=0
    titulo "COMPROBACIÓN DE CIFRADO" "ENCRYPTION CHECK"
    blk="$(tool_path blkid)"; cs="$(tool_path cryptsetup)"
    [ -z "$blk" ] && { msg_err "blkid no disponible." "blkid not available."; pausa; return 0; }
    pedir_destino dest "$DEFAULT_DEST" "Comprobacion de cifrado" "-" "" || return 0
    abrir_evidencia "$dest" "Cifrado" || return 0
    rep="$EVID_DIR/Cifrado_$(utcnow COMPACT).txt"
    {
        printf 'Comprobacion de cifrado de volumenes - UTC %s - equipo %s\n' "$(utcnow)" "$(amb_host)"
        printf 'Detecta cabeceras conocidas (LUKS, BitLocker, APFS/FileVault). VeraCrypt/TrueCrypt NO\n'
        printf 'tienen cabecera reconocible: un volumen sin sistema de archivos puede ser uno de ellos.\n\n'
        while IFS= read -r d; do
            n=$((n + 1))
            t="$("$blk" -p -o value -s TYPE -- "$d" 2>/dev/null)"
            case "$t" in
                crypto_LUKS) printf '%s: LUKS%s\n' "$d" "$([ -n "$cs" ] && "$cs" luksDump -- "$d" 2>/dev/null | awk '/^Version:/{print " version "$2}')" ;;
                BitLocker|bitlocker) printf '%s: BitLocker\n' "$d" ;;
                apfs) printf '%s: APFS (puede estar cifrado con FileVault)\n' "$d" ;;
                '') printf '%s: sin firma reconocible (vacio, desconocido o cifrado sin cabecera)\n' "$d" ;;
                *) printf '%s: %s\n' "$d" "$t" ;;
            esac
        done < <(lsblk -nrpo NAME 2>/dev/null)
        [ "$n" -gt 0 ] || printf 'NO COMPROBADO: lsblk no esta disponible o no devolvio ningun dispositivo. Este informe NO dice que no haya cifrado.\n'
        printf '\nVolumenes cifrados ABIERTOS ahora (mapeos dm-crypt; sus datos estan accesibles en claro):\n'
        lsblk -nrpo NAME,TYPE,MOUNTPOINT 2>/dev/null | awk '$2=="crypt"{print "  "$0; f=1} END{if(!f) print "  ninguno"}'
        printf '\nSi hay un volumen cifrado abierto, adquiera su contenido (copia logica o imagen del\n'
        printf 'mapeo /dev/mapper/...) ANTES de apagar: tras apagar hara falta la clave.\n'
    } > "$rep"
    cat -- "$rep"
    seal_track "$rep"
    if [ "$n" -gt 0 ]; then log_event "Comprobacion de cifrado registrada en $rep ($n dispositivos)."
    else
        msg_err "No se pudo enumerar ningún dispositivo (lsblk): el cifrado NO se ha comprobado." "No device could be listed (lsblk): encryption has NOT been checked."
        log_event "Comprobacion de cifrado NO realizada: lsblk no devolvio ningun dispositivo ($rep)." "Cifrado" "NO_VERIFICADO"
    fi
    hash_evidence "$rep" FILE "$rep.hash.txt" "Cifrado"
    pausa
    cerrar_evidencia "Comprobacion de cifrado"
}

modulo_discos() {
    local op
    while :; do
        titulo "DISCOS" "DISKS"
        printf '1. %s\n2. %s\n3. %s\n0. %s\n' "$(T 'Imagen física de un disco o partición' 'Physical image of a disk or partition')" \
            "$(T 'Copia lógica de una carpeta' 'Logical copy of a folder')" "$(T 'Comprobar cifrado de volúmenes' 'Check volume encryption')" "$(T 'Volver' 'Back')"
        preguntar op "Selecciona una opción: " "Select an option: "
        case "$op" in
            1) discos_imagen ;;
            2) discos_copia_logica ;;
            3) discos_cifrado ;;
            *) return 0 ;;
        esac
        [ -n "${AMB_EOF:-}" ] && return 0
    done
}

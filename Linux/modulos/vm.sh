# shellcheck shell=bash
# AMBARDFIR Linux - Modulo 4: maquinas virtuales.
#  1. KVM/QEMU (libvirt): volcado de memoria de una VM en ejecucion (virsh dump --memory-only).
#  2. KVM/QEMU (libvirt): definicion XML y copia de sus discos.
#  3. Conversion de un disco virtual (qcow2/vmdk/vdi/vhdx) a RAW con qemu-img o VBoxManage.
#  4. Copia verificada de los archivos de una VM de cualquier hipervisor (VMware .vmdk/.vmem/
#     .vmss, VirtualBox .vdi/.sav, Hyper-V .vhdx/.vmrs...): hash del origen y de la copia.

# vm_nombre_copia <carpeta> <nombre>: el mismo nombre salvo que ESE nombre (o su hash o su log) ya este
# ocupado. No vale nombre_unico, que aparta tambien los que comparten base: Lab.vmx, Lab.vmdk y Lab.nvram
# van juntos y la configuracion de la VM busca sus discos por el nombre.
vm_nombre_copia() {
    local d="$1" n="$2" u i=1 base ext
    base="${n%.*}"; ext=''; [ "$base" != "$n" ] && ext=".${n##*.}"; u="$n"
    while [ -e "$d/$u" ] || [ -L "$d/$u" ] || [ -e "$d/$u.sha256.txt" ] || [ -e "$d/${u}_errores.log" ]; do
        u="${base}_$(utcnow COMPACT)$([ $i -gt 1 ] && printf '_%s' "$i")$ext"; i=$((i + 1))
    done
    printf '%s' "$u"
}

# vm_copia_verificada <archivo_origen> <carpeta_destino> <etiqueta>: copia preservando fechas,
# hashea origen y copia con SHA-256 y registra si coinciden. 0 = coinciden, 1 = distintos o copia
# fallida, 2 = copiado pero SIN VERIFICAR (algun hash no termino: CTRL+C o error de lectura).
vm_copia_verificada() {
    local f="$1" d="$2" lab="$3" n out h1 h2 rc
    n="$(vm_nombre_copia "$d" "$(sanitize_filename "$(basename "$f")")")"; out="$d/$n"
    acquire "$lab" "$(tool_version "$(command -v cp)")" "$d/${n}_errores.log" -- cp --preserve=timestamps --sparse=always -- "$f" "$out"; rc=$?
    if [ "$rc" -ne 0 ]; then
        # Copia abortada o fallida: lo que quedo se documenta con un testigo, sin tocarlo.
        [ -e "$out" ] && mark_partial "$d" "${n%.*}" cp "$rc" "$f" "$(stat -c %s -- "$f" 2>/dev/null)"
        return 1
    fi
    h1="$(sha256_de "$f")"; h2="$(sha256_de "$out")"
    printf '%s  %s (origen)\n%s  %s (copia)\n' "${h1:-SIN HASH}" "$f" "${h2:-SIN HASH}" "$n" > "$out.sha256.txt"; seal_track "$out.sha256.txt"
    if [ -z "$h1" ] || [ -z "$h2" ]; then
        msg_warn "El SHA-256 de $f o de su copia no terminó (interrumpido o error de lectura): copia SIN verificar." "The SHA-256 of $f or of its copy did not finish (interrupted or read error): copy NOT verified."
        log_event "$lab: $f copiado a $out, pero el SHA-256 $([ -z "$h1" ] && echo 'del origen' || echo 'de la copia') no termino (interrumpido o error de lectura). Copia SIN VERIFICAR." "$lab" "NO_VERIFICADO"
        return 2
    fi
    if [ "$h1" = "$h2" ]; then
        log_event "$lab: $f copiado a $out; SHA-256 origen = copia ($h1)." "$lab" "EXITO"; return 0
    fi
    msg_err "El hash de la copia de $f NO coincide con el origen (¿VM en ejecución?)." "The hash of the copy of $f does NOT match the source (VM running?)."
    log_event "$lab: SHA-256 de $f ($h1) NO COINCIDE con la copia ($h2). El archivo cambio durante la copia (VM en ejecucion) o hubo error de lectura." "$lab" "PARCIAL"
    return 1
}

# vm_estado_copia <copiados> <mal> <sin_verificar> <omitidos> -> EXITO | NO_VERIFICADO | PARCIAL.
# Nada copiado, algo que falla o algo que falta es PARCIAL.
vm_estado_copia() {
    if [ "$1" -eq 0 ] || [ "$2" -gt 0 ] || [ "$4" -gt 0 ]; then printf PARCIAL
    elif [ "$3" -gt 0 ]; then printf NO_VERIFICADO; else printf EXITO; fi
}
# vm_resumen <estado> <texto ES> <texto EN>: el resultado de la copia tambien en pantalla.
vm_resumen() { if [ "$1" = EXITO ]; then msg_ok "$2" "$3"; else msg_err "$1 - $2" "$1 - $3"; fi; }

# vm_qcow2_base <archivo>: disco base (backing file) que cita la cabecera de un qcow2; vacio si no tiene.
# Un snapshot externo de libvirt solo guarda los cambios: sin su base no se puede leer. Se mira la
# cabecera y no "qemu-img info" para no depender de el ni chocar con el bloqueo de una VM encendida.
vm_qcow2_base() {
    local h off len b
    h="$(head -c 20 -- "$1" 2>/dev/null | od -An -v -tx1 | tr -d ' \n')"
    [ "${h:0:8}" = 514649fb ] || return 0
    off=$((16#${h:16:16})); len=$((16#${h:32:8}))
    [ "$off" -gt 0 ] && [ "$len" -gt 0 ] && [ "$len" -le 1023 ] || return 0
    b="$(tail -c +"$((off + 1))" -- "$1" 2>/dev/null | head -c "$len")"
    # Una ruta relativa lo es a la carpeta del propio disco; "nbd:..." o "json:..." no son archivos.
    case "$b" in ''|/*|*:*) ;; *) b="$(dirname -- "$1")/$b" ;; esac
    printf '%s' "$b"
}

# vm_ruta_saneada <ruta relativa>: la misma ruta con cada carpeta saneada por separado.
vm_ruta_saneada() {
    local r="$1/" o='' c
    while [ -n "$r" ]; do c="${r%%/*}"; r="${r#*/}"; [ -n "$c" ] && o="$o${o:+/}$(sanitize_name "$c" 255)"; done
    printf '%s' "$o"
}

# vm_refs_discos <carpeta>: discos que citan los .vmx, .vbox y descriptores .vmdk de la carpeta (uno
# por linea). Un clon enlazado o un disco en otra unidad NO estan en la carpeta de la VM. Un extent
# de un descriptor puede ser un disco FISICO (/dev/sdb, \\.\PhysicalDrive1): no tiene extension.
vm_refs_discos() {
    local f
    while IFS= read -r -d '' f; do
        head -c 1048576 -- "$f" | tr -d '\000\r' | grep -aoiE '(fileName|parentFileNameHint)[[:space:]]*=[[:space:]]*"[^"]+"|location="[^"]+"|^(RW|RDONLY)[[:space:]][^"]*"[^"]+"' | sed -E -e 's/^(RW|RDONLY)[[:space:]][^"]*"((\/dev\/|\\\\\.\\)[^"]*)".*$/AMB_FISICO \2/I' -e 's/^[^"]*"([^"]*)".*$/\1/' -e 's/&amp;/\&/g'
    done < <(find "$1" -type f \( -iname '*.vmx' -o -iname '*.vbox' -o -iname '*.vmdk' \) -print0 2>/dev/null) | grep -E '^AMB_FISICO |\.([vV][mM][dD][kK]|[vV][dD][iI]|[aA]?[vV][hH][dD][xX]?|[qQ][cC][oO][wW]2?|[qQ][eE][dD]|[rR][aA][wW]|[iI][mM][gG]|[hH][dD][dDsS])$' | sed 's/^AMB_FISICO //' | LC_ALL=C sort -u
}

# vm_ref_situacion <ruta citada> <carpeta de la VM> <veces que se cita ese nombre>: 0 si es el archivo
# de la carpeta con ese nombre, 1 si es otro. Que el nombre coincida no basta: dos discos en almacenes
# distintos pueden llamarse igual.
vm_ref_situacion() {
    local r="$1" real
    case "$r" in
        /*) if [ -e "$r" ]; then
                real="$(realpath -- "$r" 2>/dev/null)"
                case "$real" in "${2%/}"/*) return 0 ;; *) return 1 ;; esac
            fi ;;
        [A-Za-z]:*|'\\'*|*..[/\\]*) ;;
        *) return 0 ;;
    esac
    # Ruta de otro sistema o de antes de mover la carpeta: vale si nadie mas cita ese nombre.
    [ "$3" -le 1 ]
}

vm_elegir_dominio() {
    local __v="$1" vs d
    vs="$(tool_path virsh)"
    [ -z "$vs" ] && { msg_err "virsh no está disponible." "virsh is not available."; pausa; return 1; }
    "$vs" list --all 2>&1
    preguntar d "Nombre de la VM (0=volver): " "VM name (0=back): "
    [ "$d" = 0 ] || [ -z "$d" ] && return 1
    "$vs" dominfo -- "$d" >/dev/null 2>&1 || { msg_err "No existe la VM $d." "VM $d does not exist."; pausa; return 1; }
    printf -v "$__v" '%s' "$d"
}

vm_libvirt_memoria() {
    local dom vs dest out rc estado
    vm_elegir_dominio dom || return 0
    vs="$(tool_path virsh)"
    estado="$("$vs" domstate -- "$dom" 2>/dev/null)"
    [ "$estado" != running ] && { msg_err "La VM no está en ejecución ($estado): no hay memoria que volcar." "The VM is not running ($estado): no memory to dump."; pausa; return 0; }
    pedir_destino dest "$DEFAULT_DEST" "Memoria de VM" "-" "" || return 0
    abrir_evidencia "$dest" "VM_$(sanitize_name "$dom")" || return 0
    out="$EVID_DIR/$(nombre_unico "$EVID_DIR" "$(sanitize_name "$dom")_memoria.elf")"
    local inf; inf="$EVID_DIR/$(nombre_unico "$EVID_DIR" dominfo.txt)"
    "$vs" dominfo -- "$dom" > "$inf" 2>&1; seal_track "$inf"
    # --live: la VM sigue en ejecucion (sin --live libvirt la pausa durante el volcado).
    acquire "Memoria_VM_virsh" "$(tool_version "$vs")" "$EVID_DIR/memoria_errores.log" -- "$vs" dump --live --memory-only --format elf -- "$dom" "$out"; rc=$?
    if [ "$rc" -ne 0 ] || [ ! -s "$out" ]; then
        log_event "Volcado de memoria de la VM $dom FALLIDO (codigo $rc)." "Memoria_VM" "ERROR"
        [ -f "$out" ] && mark_partial "$EVID_DIR" "$(basename "${out%.*}")" virsh "$rc" "memoria de $dom" "?"
        pausa; cerrar_evidencia "Memoria de VM fallida"; return 0
    fi
    hash_evidence "$out" FILE "$out.hash.txt" "Memoria_VM"
    pausa; cerrar_evidencia "Memoria de VM $dom"
}

vm_libvirt_discos() {
    local dom vs dest f t b estado n=0 bad=0 nv=0 i=0 est
    local -a cola=() omit=()
    local -A visto=()
    vm_elegir_dominio dom || return 0
    vs="$(tool_path virsh)"
    estado="$("$vs" domstate -- "$dom" 2>/dev/null)"
    if [ "$estado" = running ]; then
        msg_warn "La VM está EN EJECUCIÓN: la copia de sus discos no será consistente." "The VM is RUNNING: copying its disks will not be consistent."
        confirmar "¿Continuar?" "Continue?" || return 0
        log_event "Copia de discos de la VM $dom EN EJECUCION: no es consistente; el hash de origen y copia puede no coincidir."
    fi
    pedir_destino dest "$DEFAULT_DEST" "Discos de VM" "-" "" || return 0
    abrir_evidencia "$dest" "VM_$(sanitize_name "$dom")" || return 0
    local xml lst
    xml="$EVID_DIR/$(nombre_unico "$EVID_DIR" definicion.xml)"; lst="$EVID_DIR/$(nombre_unico "$EVID_DIR" discos.txt)"
    "$vs" dumpxml -- "$dom" > "$xml" 2>&1; seal_track "$xml"
    "$vs" domblklist --details -- "$dom" > "$lst" 2>&1; seal_track "$lst"
    # Filas " file   disk   vda   /ruta con espacios.qcow2": se quitan el sangrado y las tres
    # primeras columnas; la ruta se conserva entera (puede tener espacios). Los discos que no son
    # archivos (volumen LVM, red, pool) no se copian aqui, y se dice.
    while IFS=$'\t' read -r t f; do
        if [ "$t" = file ] && [ -f "$f" ]; then cola+=("$f"); else omit+=("$t $f"); fi
    done < <(awk '$2 == "disk" || $2 == "lun" {t = $1; sub(/^[ \t]+/, ""); sub(/^[^ \t]+[ \t]+[^ \t]+[ \t]+[^ \t]+[ \t]+/, ""); sub(/[ \t\r]+$/, ""); print t "\t" $0}' "$lst")
    ACQ_ABORTED=0
    while [ "$i" -lt "${#cola[@]}" ]; do
        f="${cola[$i]}"; i=$((i + 1))
        [ -n "${visto[$f]:-}" ] && continue
        visto[$f]=1; n=$((n + 1))
        vm_copia_verificada "$f" "$EVID_DIR" "Disco_VM"; case $? in 0) ;; 2) nv=$((nv + 1)) ;; *) bad=$((bad + 1)) ;; esac
        [ "${ACQ_ABORTED:-0}" = 1 ] && break
        b="$(vm_qcow2_base "$f")"
        if [ -n "$b" ]; then
            log_event "Disco $f de $dom: es un snapshot externo, solo guarda los cambios sobre su base $b. Se copia tambien la base."
            if [ -f "$b" ]; then cola+=("$b"); else omit+=("base $b (de $f)"); fi
        fi
    done
    for f in ${omit[@]+"${omit[@]}"}; do
        msg_warn "NO copiado: $f. Si es un dispositivo de bloque, adquiéralo con la imagen de disco (menú 3)." "NOT copied: $f. If it is a block device, acquire it with the disk image option (menu 3)."
        log_event "Disco de $dom NO copiado: $f no es un archivo local accesible." "Discos_VM" "OMITIDO"
    done
    est="$(vm_estado_copia "$n" "$bad" "$nv" "${#omit[@]}")"
    vm_resumen "$est" "Discos de $dom: $n copiados, $bad con hash distinto o error, $nv sin verificar, ${#omit[@]} no copiados." "Disks of $dom: $n copied, $bad with a different hash or error, $nv unverified, ${#omit[@]} not copied."
    log_event "Copia de discos de la VM $dom: $n discos (con sus bases), $bad con hash distinto, error o abortados, $nv sin verificar, ${#omit[@]} NO copiados$([ "${ACQ_ABORTED:-0}" = 1 ] && echo ' (copia ABORTADA por el operador: no se copiaron los discos restantes)')." "Discos_VM" "$est"
    pausa; cerrar_evidencia "Discos de VM $dom"
}

vm_convertir() {
    local src dest qi vb out rc vsize='' name h0 h1 b est=''
    titulo "CONVERTIR DISCO VIRTUAL A RAW" "CONVERT VIRTUAL DISK TO RAW"
    preguntar src "Archivo de disco virtual (0=volver): " "Virtual disk file (0=back): "
    [ "$src" = 0 ] || [ ! -f "$src" ] && return 0
    qi="$(tool_path qemu-img)"; vb="$(tool_path VBoxManage)"
    [ -z "$qi" ] && [ -z "$vb" ] && { msg_err "Ni qemu-img ni VBoxManage están disponibles." "Neither qemu-img nor VBoxManage is available."; pausa; return 0; }
    # Tamano virtual en bytes. En texto la primera linea "virtual size" es la del disco; en JSON, desde
    # qemu 8 aparece antes el tamano del archivo que lo contiene.
    [ -n "$qi" ] && vsize="$("$qi" info -- "$src" 2>/dev/null | sed -nE 's/^virtual size:.*\(([0-9]+) bytes\).*$/\1/p' | head -n1)"
    while :; do
        pedir_destino dest "$DEFAULT_DEST" "Conversion de disco virtual" AVISAR "$src" || return 0
        check_free_space "$dest" "${vsize:-0}" "Conversion de disco virtual" && break
        [ -n "${AMB_EOF:-}" ] && return 0
    done
    abrir_evidencia "$dest" "VM_conversion" || return 0
    name="$(sanitize_name "$(basename "${src%.*}")")"
    out="$EVID_DIR/$(nombre_unico "$EVID_DIR" "$name.raw")"
    # El origen solo se lee: se hashea antes para poder demostrar que no cambio.
    b="$(vm_qcow2_base "$src")"
    [ -n "$b" ] && log_event "Conversion: $src es un snapshot externo sobre $b; el RAW junta los dos. El SHA-256 de control es solo el de $src."
    h0="$(sha256_de "$src")"
    printf '%s  %s\n' "${h0:-# SIN HASH (interrumpido o error de lectura):}" "$src" > "$out.origen.sha256.txt"; seal_track "$out.origen.sha256.txt"
    if [ -n "$qi" ]; then
        "$qi" info -- "$src" > "$out.qemu-img_info.txt" 2>&1; seal_track "$out.qemu-img_info.txt"
        acquire "Conversion_qemu-img" "$(tool_version "$qi")" "$EVID_DIR/conversion_errores.log" -- "$qi" convert -p -O raw -- "$src" "$out"; rc=$?
    else
        acquire "Conversion_VBoxManage" "$(tool_version "$vb")" "$EVID_DIR/conversion_errores.log" -- "$vb" clonemedium disk "$src" "$out" --format RAW; rc=$?
    fi
    if [ "$rc" -ne 0 ] || [ ! -s "$out" ]; then
        log_event "Conversion de $src FALLIDA (codigo $rc)." "Conversion" "ERROR"
        [ -f "$out" ] && mark_partial "$EVID_DIR" "$(basename "${out%.*}")" conversion "$rc" "$src" "${vsize:-?}"
        pausa; cerrar_evidencia "Conversion fallida"; return 0
    fi
    h1="$(sha256_de "$src")"
    if [ -z "$h0" ] || [ -z "$h1" ]; then
        est=NOVERIF
        msg_warn "El SHA-256 del disco de origen no terminó (interrumpido o error de lectura): no se puede decir si cambió durante la conversión." "The SHA-256 of the source disk did not finish (interrupted or read error): whether it changed during the conversion is unknown."
        log_event "Conversion: el SHA-256 de $src $([ -z "$h0" ] && echo antes || echo despues) de convertir no termino (interrumpido o error de lectura); NO se pudo comprobar si el origen cambio." "Conversion" "NO_VERIFICADO"
    elif [ "$h0" = "$h1" ]; then
        log_event "Conversion: el disco virtual de origen $src no cambio durante la conversion (SHA-256 $h0 antes y despues)."
    else
        est=NOVERIF
        msg_err "El disco de origen CAMBIÓ durante la conversión (¿VM en ejecución?): el RAW no corresponde a un único estado del disco." "The source disk CHANGED during the conversion (VM running?): the RAW does not match a single state of the disk."
        log_event "Conversion: el SHA-256 del disco virtual de origen $src CAMBIO durante la conversion (antes $h0, despues $h1; VM en ejecucion?)." "Conversion" "AVISO"
    fi
    if [ -n "$vsize" ] && [ "$(stat -c %s -- "$out")" != "$vsize" ]; then
        est=PARCIAL
        msg_err "El RAW ($(stat -c %s -- "$out") bytes) no tiene el tamaño virtual del disco ($vsize bytes)." "The RAW ($(stat -c %s -- "$out") bytes) does not have the disk's virtual size ($vsize bytes)."
        log_event "Conversion: tamano RAW $(stat -c %s -- "$out") distinto del tamano virtual $vsize." "Conversion" "PARCIAL"
    fi
    hash_evidence "$out" FILE "$out.hash.txt" "Conversion_RAW" ${est:+"$est"}
    pausa; cerrar_evidencia "Conversion de disco virtual"
}

vm_copiar_archivos() {
    local src dest f rel d r b n=0 bad=0 nv=0 est fin=''
    local -a omit=() lista=() refs=()
    local -A copiado=() citado=()
    titulo "COPIA VERIFICADA DE ARCHIVOS DE UNA VM" "VERIFIED COPY OF VM FILES"
    msg_info "Para VMware, VirtualBox, Hyper-V u otros: carpeta de la VM, preferiblemente APAGADA o suspendida." "For VMware, VirtualBox, Hyper-V or others: VM folder, preferably POWERED OFF or suspended."
    msg_info "Se copian la carpeta y sus subcarpetas (en VirtualBox, los snapshots están en Snapshots/)." "The folder and its subfolders are copied (in VirtualBox, snapshots are in Snapshots/)."
    preguntar src "Carpeta de la VM (0=volver): " "VM folder (0=back): "
    [ "$src" = 0 ] || [ ! -d "$src" ] && return 0
    src="$(realpath -- "$src")"
    while :; do
        pedir_destino dest "$DEFAULT_DEST" "Archivos de VM" AVISAR "$src" NO_DENTRO || return 0
        check_free_space "$dest" "$(du -sb -- "$src" 2>/dev/null | cut -f1)" "Archivos de VM" && break
        [ -n "${AMB_EOF:-}" ] && return 0
    done
    abrir_evidencia "$dest" "VM_$(sanitize_name "$(basename "$src")")" || return 0
    ACQ_ABORTED=0
    # La lista se lee entera antes de copiar: con el bucle leyendo de find, la pregunta de un CTRL+C
    # se contestaba con los nombres que quedaban y no se copiaban. El ultimo elemento es el codigo.
    while IFS= read -r -d '' f; do lista+=("$f"); done < <(find "$src" -type f -print0; printf 'FIN %s\0' "$?")
    [ "${#lista[@]}" -gt 0 ] && fin="${lista[${#lista[@]}-1]}"
    case "$fin" in 'FIN '*) unset "lista[${#lista[@]}-1]" ;; *) fin='' ;; esac
    [ "$fin" = 'FIN 0' ] || omit+=("alguna carpeta de $src que no se pudo recorrer (find: ${fin:-interrumpido})")
    for f in ${lista[@]+"${lista[@]}"}; do
        rel="${f#"${src%/}"/}"; d="$EVID_DIR"
        case "$rel" in */*) d="$EVID_DIR/$(vm_ruta_saneada "${rel%/*}")"; mkdir -p -- "$d" ;; esac
        n=$((n + 1)); b="${f##*/}"; copiado[${b,,}]=1
        vm_copia_verificada "$f" "$d" "Archivo_VM"; case $? in 0) ;; 2) nv=$((nv + 1)) ;; *) bad=$((bad + 1)) ;; esac
        [ "${ACQ_ABORTED:-0}" = 1 ] && break
    done
    # Lo que la VM usa y no esta aqui: enlaces simbolicos y discos citados que no son de la carpeta.
    while IFS= read -r -d '' f; do omit+=("${f#"${src%/}"/} (enlace simbolico a $(readlink -- "$f"))"); done < <(find "$src" -type l -print0)
    while IFS= read -r r; do
        b="${r##*[/\\]}"; b="${b,,}"; [ -n "$b" ] || continue
        refs+=("$r"); citado[$b]=$((${citado[$b]:-0} + 1))
    done < <([ "${ACQ_ABORTED:-0}" = 1 ] || vm_refs_discos "$src")
    for r in ${refs[@]+"${refs[@]}"}; do
        b="${r##*[/\\]}"; b="${b,,}"
        if [ -z "${copiado[$b]:-}" ]; then omit+=("$r (citado en la configuracion de la VM)")
        elif ! vm_ref_situacion "$r" "$src" "${citado[$b]}"; then omit+=("$r (citado en la configuracion de la VM; el disco copiado con ese nombre es otro o no se puede saber)"); fi
    done
    for f in ${omit[@]+"${omit[@]}"}; do
        msg_warn "La VM usa algo que NO está en esta copia: $f" "The VM uses something that is NOT in this copy: $f"
        log_event "Copia de archivos de VM desde $src: NO copiado $f. Hay que adquirirlo aparte." "Archivos_VM" "OMITIDO"
    done
    est="$(vm_estado_copia "$n" "$bad" "$nv" "${#omit[@]}")"
    vm_resumen "$est" "$n archivos copiados, $bad con hash distinto o error, $nv sin verificar, ${#omit[@]} no copiados." "$n files copied, $bad with a different hash or error, $nv unverified, ${#omit[@]} not copied."
    log_event "Copia de archivos de VM desde $src (con subcarpetas): $n archivos, $bad con hash distinto o error, $nv sin verificar, ${#omit[@]} NO copiados$([ "${ACQ_ABORTED:-0}" = 1 ] && echo ' (copia ABORTADA por el operador: no se copiaron los archivos restantes)')." "Archivos_VM" "$est"
    pausa; cerrar_evidencia "Archivos de VM"
}

modulo_vm() {
    local op
    requiere_root || return 0
    while :; do
        titulo "MÁQUINAS VIRTUALES" "VIRTUAL MACHINES"
        printf '1. %s\n2. %s\n3. %s\n4. %s\n0. %s\n' \
            "$(T 'KVM/QEMU (libvirt): volcado de memoria de una VM en ejecución' 'KVM/QEMU (libvirt): memory dump of a running VM')" \
            "$(T 'KVM/QEMU (libvirt): definición y copia de discos' 'KVM/QEMU (libvirt): definition and disk copy')" \
            "$(T 'Convertir un disco virtual a RAW (qemu-img / VBoxManage)' 'Convert a virtual disk to RAW (qemu-img / VBoxManage)')" \
            "$(T 'Copia verificada de archivos de una VM (VMware, VirtualBox, Hyper-V...)' 'Verified copy of VM files (VMware, VirtualBox, Hyper-V...)')" "$(T 'Volver' 'Back')"
        preguntar op "Selecciona una opción: " "Select an option: "
        case "$op" in
            1) vm_libvirt_memoria ;; 2) vm_libvirt_discos ;; 3) vm_convertir ;; 4) vm_copiar_archivos ;;
            *) return 0 ;;
        esac
        [ -n "${AMB_EOF:-}" ] && return 0
    done
}

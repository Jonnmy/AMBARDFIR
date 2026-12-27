#!/usr/bin/env bash
# AMBARDFIR Linux - pruebas FUNCIONALES de la biblioteca y de una sesion completa.
# Trabaja SOLO en una carpeta temporal propia: no toca discos, memoria ni evidencia real.
# Uso: bash Linux/Pruebas/test_funcional.sh [--conservar]     Salida: 0 si todo pasa.
R="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
SB="$(mktemp -d "${TMPDIR:-/tmp}/amb_test.XXXXXX")" || exit 2
[ "${1:-}" = "--conservar" ] || trap 'rm -rf -- "$SB"' EXIT
export NO_COLOR=1 FORENSIC_LANG=ES LC_ALL=C.UTF-8
AMB_SOURCE_ONLY=1 . "$R/ambardfir.sh"
f="$(amb_faltan "$AMB_REQ_IMPRESCINDIBLES")"
if [ -n "$f" ]; then
    printf '[NO APLICA] Faltan utilidades imprescindibles: %s. AMBARDFIR no arranca sin ellas (comprobado por F-33 donde aplica).\n' "$f"
    out="$(printf '1\n' | NO_COLOR=1 bash "$R/ambardfir.sh" 2>&1)"; rc=$?
    if [ $rc -eq 1 ] && grep -q 'Faltan utilidades imprescindibles' <<<"$out"; then
        printf '[PASA] F-33 El framework se niega a arrancar y nombra lo que falta (rc=1)\n'; exit 3
    fi
    printf '[FALLA] F-33 El framework arranco sin utilidades imprescindibles (rc=%s)\n' "$rc"; exit 1
fi
set +u
pass=0; fail=0
ok() { pass=$((pass + 1)); printf '[PASA] %s\n' "$1"; }
ko() { fail=$((fail + 1)); printf '[FALLA] %s\n' "$1"; [ -n "${2:-}" ] && printf '        %s\n' "$2"; }
chk() { local id="$1"; shift; if "$@"; then ok "$id"; else ko "$id"; fi; }

LOG_DIR="$SB/Logs"; mkdir -p "$LOG_DIR"; EVID_DIR=''
FORENSIC_EXAMINER='Examinador "de" prueba'; FORENSIC_CASE='CASO\01'; FORENSIC_EVID=$'EV\t01'

# F-01 sanitize_name: reservados de Windows, separadores, vacio, longitud.
chk "F-01 sanitize_name" eval '[ "$(sanitize_name "CON")" = "_CON" ] && [ "$(sanitize_name "a/b\\c:d*")" = "a_b_c_d_" ] &&
    [ "$(sanitize_name "   ")" = "SIN_DATO" ] && [ "$(sanitize_name "x.. ")" = "x_" ] && [ "$(sanitize_name "$(printf "%0100d" 0)" | wc -c)" -eq 64 ]'
# F-02 sanitize_filename conserva la extension al recortar.
n="$(sanitize_filename "$(printf 'a%.0s' {1..100}).E01")"
chk "F-02 sanitize_filename conserva .E01 (${#n} car.)" eval '[ "${n##*.}" = E01 ] && [ ${#n} -le 64 ]'
# F-03 trim_dest_slash.
d1='/mnt/x///'; d2='/'; trim_dest_slash d1; trim_dest_slash d2
chk "F-03 trim_dest_slash" eval '[ "$d1" = /mnt/x ] && [ "$d2" = / ]'
# F-04 validate_dest_dir: relativa y con control rechazadas; valida creada sin restos.
chk "F-04 validate_dest_dir" eval '! validate_dest_dir rel/x && ! validate_dest_dir "$SB/a$(printf "\001")b" &&
    validate_dest_dir "$SB/dest ok" && [ -z "$(ls -A "$SB/dest ok")" ]'
# F-05 json_str / json_unstr ida y vuelta (comillas, barras, tabulador, \u en texto, no ASCII).
s=$'C:\\ruta "x"\t\\ubead ñ€'
chk "F-05 json_str/json_unstr ida y vuelta" eval '[ "$(json_unstr "$(json_str "$s")")" = "$s" ] && [ "$(json_str $'"'"'a\tb'"'"')" = "a\\u0009b" ]'
# F-06 log_event: formato y UTC.
log_event "evento de prueba" "PRUEBA" "EXITO"
l="$(tail -n1 "$LOG_DIR/Forensic_Journal_Global.log")"
chk "F-06 Formato del diario" eval '[[ "$l" =~ ^\[[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z\]\ \[.+\ -\ .+\]\ \[Examinador:\ Examinador\ \"de\"\ prueba\]\ \[SISTEMA\]\ \[-\]\ \[PRUEBA\]\ \[EXITO\]\ evento\ de\ prueba$ ]]'
# F-07 acquire devuelve el codigo REAL y lo registra.
acquire "Prueba_rc" "sh" "-" -- sh -c 'exit 3' >/dev/null 2>&1; rc=$?
chk "F-07 acquire devuelve el codigo real (3)" eval '[ $rc -eq 3 ] && grep -q "codigo      : 3" "$LOG_DIR/Forensic_Commands.log"'
# F-08 acquire conserva argumentos con espacios, comillas y $ sin interpretarlos.
acquire "Prueba_args" "sh" "-" -- sh -c 'printf "%s" "$1" > "$2"' sh 'a "b" $HOME `x`' "$SB/arg.txt" >/dev/null 2>&1
chk "F-08 acquire no interpreta argumentos" eval '[ "$(cat "$SB/arg.txt")" = '"'"'a "b" $HOME `x`'"'"' ]'
# F-09 hash_evidence de archivo y carpeta: coincide con sha256sum y cuenta archivos.
mkdir -p "$SB/ev/sub"; printf 'uno' > "$SB/ev/a.bin"; printf 'dos' > "$SB/ev/sub/b b.bin"
HE_MODO=SHA256; hash_evidence "$SB/ev/a.bin" FILE "$SB/a.hash" "Prueba" >/dev/null
hash_evidence "$SB/ev" DIR "$SB/ev/dir.hash" "Prueba" >/dev/null; rd=$?
chk "F-09 hash_evidence FILE/DIR" eval 'grep -q "^$(sha256sum "$SB/ev/a.bin" | cut -c1-64) " "$SB/a.hash" && [ $rd -eq 0 ] && [ "$(grep -c "^[0-9a-f]\{64\} " "$SB/ev/dir.hash")" -eq 2 ]'
# F-10 Ya no hay opcion "sin hash": la 4 calcula SHA-256 + MD5 + SHA-1 y el diario nombra los algoritmos.
HE_MODO=''; printf '4\n' | { hash_evidence "$SB/ev/a.bin" FILE "$SB/n.hash" "Prueba" >/dev/null; }
chk "F-10 Opcion 4 = SHA-256 + MD5 + SHA-1 (sin opcion 'ninguno')" eval 'grep -q "^$(sha256sum "$SB/ev/a.bin" | cut -c1-64) " "$SB/n.hash" && grep -q "^$(md5sum "$SB/ev/a.bin" | cut -c1-32) " "$SB/n.hash" &&
    grep -q "^$(sha1sum "$SB/ev/a.bin" | cut -c1-40) " "$SB/n.hash" && grep -q "algoritmos: SHA-256, MD5, SHA-1" "$LOG_DIR/Forensic_Journal_Global.log"'
# F-11 nombre_unico: nunca devuelve un nombre existente.
: > "$SB/ev/img.dd"; u="$(nombre_unico "$SB/ev" img.dd)"
chk "F-11 nombre_unico ($u)" eval '[ "$u" != img.dd ] && [ "${u%.dd}" != "$u" ] && [ ! -e "$SB/ev/$u" ]'
# F-12 mark_partial crea testigo y no toca la imagen.
printf 'parcial' > "$SB/ev/disco.dd"; h0="$(sha256sum "$SB/ev/disco.dd")"
mark_partial "$SB/ev" disco dc3dd 1 /dev/prueba 100 >/dev/null
chk "F-12 mark_partial" eval 'ls "$SB/ev"/disco_PARCIAL_*.txt >/dev/null 2>&1 && [ "$(sha256sum "$SB/ev/disco.dd")" = "$h0" ] && grep -q "disco.dd - 7 bytes" "$SB/ev"/disco_PARCIAL_*.txt'
# F-13 check_dest_not_source: mismo sistema de archivos -> BLOQUEAR rechaza; AVISAR con N rechaza, con S acepta.
mkdir -p "$SB/origen"
check_dest_not_source "$SB/dest ok" "$SB/origen" Prueba BLOQUEAR >/dev/null 2>&1; b=$?
printf 'N\n' | { check_dest_not_source "$SB/dest ok" "$SB/origen" Prueba AVISAR >/dev/null 2>&1; }; an=$?
printf 'S\n' | { check_dest_not_source "$SB/dest ok" "$SB/origen" Prueba AVISAR >/dev/null 2>&1; }; as=$?
chk "F-13 check_dest_not_source (bloquear=$b avisar-N=$an avisar-S=$as)" eval '[ $b -eq 1 ] && [ $an -eq 1 ] && [ $as -eq 0 ]'
# F-14 dest_inside_source.
chk "F-14 dest_inside_source" eval 'dest_inside_source "$SB/origen/x" "$SB/origen" && dest_inside_source "$SB/origen" "$SB/origen/" && ! dest_inside_source "$SB/origenB" "$SB/origen"'
# F-15 espacio libre: medible; una necesidad enorme con N se rechaza.
printf 'N\n' | { check_free_space "$SB" 999999999999999999 Prueba >/dev/null 2>&1; }; cf=$?
chk "F-15 free_bytes/check_free_space" eval '[[ "$(free_bytes "$SB")" =~ ^[0-9]+$ ]] && [ $cf -eq 1 ]'
# F-16 preguntar: ultima linea sin salto se conserva; fin de entrada marca AMB_EOF.
printf 'abc' | { preguntar v "" "" ; [ "$v" = abc ]; }; p1=$?
( : | { AMB_EOF=''; preguntar v "" "" x; [ "$v" = x ] && [ "$AMB_EOF" = 1 ]; } ); p2=$?
chk "F-16 preguntar con EOF" eval '[ $p1 -eq 0 ] && [ $p2 -eq 0 ]'

# --- Sellos -------------------------------------------------------------------
L2="$SB/sellos"; mkdir -p "$L2"
printf 'linea 1\n' > "$L2/Forensic_Journal_Global.log"; printf 'cmd\n' > "$L2/Forensic_Commands.log"
seal_emit "$L2" "Sello 1" "$L2/Forensic_Journal_Global.log" "$L2/Forensic_Commands.log" >/dev/null
printf 'linea 2\n' >> "$L2/Forensic_Journal_Global.log"
seal_emit "$L2" 'Sello "2" con \ barra' "$L2/Forensic_Journal_Global.log" "$L2/Forensic_Commands.log" >/dev/null
printf 'linea 3\n' >> "$L2/Forensic_Journal_Global.log"
seal_emit "$L2" "Sello 3" "$L2/Forensic_Journal_Global.log" "$L2/Forensic_Commands.log" >/dev/null
seal_verify "$L2" >/dev/null; v=$?
chk "F-17 Sellos: 3 sellos encadenados verifican (rc=$v)" eval '[ $v -eq 0 ] && [ "$(grep -c "\"prev\":\"0\{64\}\"" "$L2/Forensic_Seals.jsonl")" -eq 1 ]'
cp -a "$L2" "$SB/s_mod"; sed -i '1s/linea 1/linea X/' "$SB/s_mod/Forensic_Journal_Global.log"
o="$(seal_verify "$SB/s_mod" "$L2=$SB/s_mod" 2>&1)"; v=$?
chk "F-18 Sellos: registro modificado se detecta" eval '[ $v -eq 1 ] && grep -q "han CAMBIADO" <<<"$o"'
cp -a "$L2" "$SB/s_trunc"; truncate -s 5 "$SB/s_trunc/Forensic_Journal_Global.log"
o="$(seal_verify "$SB/s_trunc" "$L2=$SB/s_trunc" 2>&1)"; v=$?
chk "F-19 Sellos: registro truncado se detecta" eval '[ $v -eq 1 ] && grep -q "MAS CORTO" <<<"$o"'
cp -a "$L2" "$SB/s_del"; sed -i '2d' "$SB/s_del/Forensic_Seals.jsonl"
o="$(seal_verify "$SB/s_del" 2>&1)"; v=$?
chk "F-20 Sellos: sello intermedio eliminado se detecta" eval '[ $v -eq 1 ] && grep -q "no se encadena" <<<"$o"'
cp -a "$L2" "$SB/s_edit"; sed -i '1s/"Sello 1"/"Sello 9"/' "$SB/s_edit/Forensic_Seals.jsonl"
o="$(seal_verify "$SB/s_edit" 2>&1)"; v=$?
chk "F-21 Sellos: sello editado se detecta" eval '[ $v -eq 1 ] && grep -q "sello modificado" <<<"$o"'
mkdir -p "$SB/vacio"; seal_verify "$SB/vacio" >/dev/null; v=$?
chk "F-22 Sellos: carpeta sin sellos devuelve 2" eval '[ $v -eq 2 ]'
mv "$L2" "$SB/movido"; o="$(seal_verify "$SB/movido" "$L2=$SB/movido" 2>&1)"; v=$?
chk "F-23 Sellos: carpeta movida verifica con remapeo" eval '[ $v -eq 0 ]'
mv "$SB/movido" "$L2"
# F-24 Concurrencia: 8 sellos simultaneos no bifurcan la cadena (flock).
for i in 1 2 3 4 5 6 7 8; do seal_emit "$L2" "concurrente $i" "$L2/Forensic_Journal_Global.log" >/dev/null & done; wait
seal_verify "$L2" >/dev/null; v=$?
chk "F-24 Sellos concurrentes: cadena integra (11 sellos)" eval '[ $v -eq 0 ] && [ "$(wc -l < "$L2/Forensic_Seals.jsonl")" -eq 11 ]'
# F-25 Sellos con CRLF (como los escribe Windows) se verifican igual.
cp -a "$L2" "$SB/s_crlf"; sed -i 's/$/\r/' "$SB/s_crlf/Forensic_Seals.jsonl"
seal_verify "$SB/s_crlf" >/dev/null; v=$?
chk "F-25 Sellos con finales CRLF verifican" eval '[ $v -eq 0 ]'
# F-26 verificar_sellos.sh: codigos de salida.
bash "$R/verificar_sellos.sh" "$L2/" >/dev/null; v1=$?; bash "$R/verificar_sellos.sh" "$SB/s_mod" "$L2=$SB/s_mod" >/dev/null; v2=$?; bash "$R/verificar_sellos.sh" >/dev/null 2>&1; v3=$?
chk "F-26 verificar_sellos.sh (0/1/2 = $v1/$v2/$v3)" eval '[ $v1 -eq 0 ] && [ $v2 -eq 1 ] && [ $v3 -eq 2 ]'

# --- Modulos ------------------------------------------------------------------
# F-27 adb_q: la ruta llega intacta a una shell POSIX (comillas, $, ;, espacios).
p=$'/sdcard/a b\'c;$(id)`x`'
chk "F-27 adb_q protege la ruta para la shell del dispositivo" eval '[ "$(sh -c "printf %s $(adb_q "$p")")" = "$p" ]'
# F-28 discos_hash_log extrae el SHA-256 del log de la herramienta.
printf 'input results\n   a1B2%060d (sha256)\n' 0 > "$SB/t.log"
chk "F-28 discos_hash_log" eval '[ "$(discos_hash_log "$SB/t.log")" = "a1b2$(printf %060d 0)" ]'
# F-29 Cada modulo sin root se niega sin hacer nada.
AMB_ROOT_OK=0; o="$(printf '\n' | modulo_ram 2>&1)"
chk "F-29 Modulo RAM exige root" eval 'grep -q "necesita root" <<<"$o"'
AMB_ROOT_OK=1

# --- Regresiones de la auditoria (sin dispositivos reales: lsblk, docker y adb simulados) ---
# F-34 disk_roots_dev: LVM sobre sda2 -> sda; md sobre sda2 y sdb1 -> "sda sdb" (lsblk simulado).
# Formato del lsblk REAL (util-linux 2.41, prueba R2-11): en el recorrido inverso la fila sin
# PKNAME es el propio dispositivo, por eso se filtra por TYPE.
o1="$(lsblk() { case "$*" in *-nrs*TYPE*) printf 'vg-lv lvm\nsda2 part\nsda disk\n' ;; *-nrs*PKNAME*) printf 'vg-lv \nsda2 dm-0\nsda sda2\n' ;; *) return 1 ;; esac; }; disk_roots_dev /dev/mapper/vg-lv)"
o2="$(lsblk() { case "$*" in *-nrs*TYPE*) printf 'md0 raid1\nsda2 part\nsda disk\nsdb1 part\nsdb disk\n' ;; *) return 1 ;; esac; }; disk_roots_dev /dev/md0)"
o3="$(lsblk() { case "$*" in *-nrs*) return 1 ;; *PKNAME*) printf 'sda\n' ;; esac; }; disk_roots_dev /dev/sda2)"
chk "F-34 disk_roots_dev resuelve hasta el disco ('$o1' / '$o2' / sin -s: '$o3')" eval '[ "$o1" = sda ] && [ "$o2" = "sda sdb" ] && [ "$o3" = sda ] && grep -q "no permite el recorrido inverso" "$LOG_DIR/Forensic_Journal_Global.log"'
# F-35 check_dest_not_source: se bloquea si los conjuntos de discos se cortan (LVM en sda2 frente a sda).
( disk_of_path() { case "$1" in *destlvm*|"$SB") printf 'sdc sda' ;; *) printf 'sda' ;; esac; }
  check_dest_not_source "$SB/destlvm" "$SB/origen" Prueba BLOQUEAR ) >/dev/null 2>&1; c1=$?
( disk_of_path() { case "$1" in "$SB/origen") printf 'sda' ;; *) printf 'sdc' ;; esac; }
  check_dest_not_source "$SB" "$SB/origen" Prueba BLOQUEAR ) >/dev/null 2>&1; c2=$?
chk "F-35 check_dest_not_source con varios discos (comun=$c1 distinto=$c2)" eval '[ $c1 -eq 1 ] && [ $c2 -eq 0 ]'
# F-36 pedir_destino: un destino bloqueado (mismo disco/sistema de archivos) no crea nada.
printf '%s\n0\n' "$SB/nuevo_bloq/sub" | { pedir_destino dvar "$SB/x" Prueba BLOQUEAR "$SB/origen" >/dev/null 2>&1; }; pb=$?
chk "F-36 Destino bloqueado: no se crea ninguna carpeta (rc=$pb)" eval '[ $pb -eq 1 ] && [ ! -e "$SB/nuevo_bloq" ]'
# F-37 vm_convertir sin qemu-img (VBoxManage simulado) con set -u: vsize no queda sin definir.
mkdir -p "$SB/bin"; printf 'disco virtual' > "$SB/disco.vdi"
printf '#!/bin/sh\n[ "$1" = clonemedium ] && cp -- "$3" "$4"\n' > "$SB/bin/VBoxManage"; chmod +x "$SB/bin/VBoxManage"
o="$( ( set -u; DEFAULT_DEST="$SB/vmdest"
        tool_path() { case "$1" in qemu-img) return 1 ;; VBoxManage) printf '%s' "$SB/bin/VBoxManage" ;; *) command -v -- "$1" ;; esac; }
        printf '%s\n\nS\n3\n\n' "$SB/disco.vdi" | vm_convertir ) 2>&1 )"; rv=$?
chk "F-37 vm_convertir sin qemu-img no aborta por vsize sin definir (rc=$rv)" eval '[ $rv -eq 0 ] && ! grep -q "unbound variable\|variable sin asignar" <<<"$o" && ls "$SB"/vmdest/*/VM_conversion/disco.raw >/dev/null 2>&1'
# F-38 JSON con saltos de linea (tambien finales): \u000a como en Windows, ida y vuelta exacta.
s=$'a\nb\n\n'; j="$(json_str "$s")"; r="$(json_unstr "$j"; printf x)"; r="${r%x}"
mkdir -p "$SB/nl"; nf="$SB/nl/f"$'\n'; printf 'x' > "$nf"
seal_emit "$SB/nl" "salto" "$nf" >/dev/null; seal_verify "$SB/nl" >/dev/null 2>&1; v=$?
chk "F-38 json_str/json_unstr con saltos finales ($j) y sello de una ruta con salto (rc=$v)" eval '[ "$j" = "a\\u000ab\\u000a\\u000a" ] && [ "$r" = "$s" ] && [ $v -eq 0 ]'
# F-39 verificar_sellos.sh --esperado: coincide 0, no coincide 1, hash mal formado 2.
h="$(tail -n1 "$L2/Forensic_Seals.jsonl" | sed 's/.*"chain":"\([0-9a-f]*\)".*/\1/')"
bash "$R/verificar_sellos.sh" "$L2" --esperado "$h" >/dev/null; e1=$?
o="$(bash "$R/verificar_sellos.sh" "$L2" --esperado "$(printf 'f%.0s' {1..64})")"; e2=$?
bash "$R/verificar_sellos.sh" "$L2" --esperado abc >/dev/null 2>&1; e3=$?
chk "F-39 verificar_sellos.sh --esperado (0/1/2 = $e1/$e2/$e3)" eval '[ $e1 -eq 0 ] && [ $e2 -eq 1 ] && [ $e3 -eq 2 ] && grep -q "NO COINCIDE" <<<"$o"'
# F-40 Sin el bloqueo de los sellos no se escribe ningun sello.
if command -v flock >/dev/null 2>&1; then
    L3="$SB/lock"; mkdir -p "$L3"; printf 'x\n' > "$L3/Forensic_Journal_Global.log"
    seal_emit "$L3" "previo" "$L3/Forensic_Journal_Global.log" >/dev/null
    ( flock 9; sleep 4 ) 9>>"$L3/.Forensic_Seals.lock" & lp=$!; sleep 0.5
    AMB_SEAL_LOCK_WAIT=1 seal_emit "$L3" "bloqueado" "$L3/Forensic_Journal_Global.log" >/dev/null 2>&1; lk=$?; wait "$lp"
    chk "F-40 Bloqueo de sellos no obtenido: no se sella (rc=$lk)" eval '[ $lk -ne 0 ] && [ "$(wc -l < "$L3/Forensic_Seals.jsonl")" -eq 1 ]'
else
    printf '[OMITIDA] F-40 flock no esta instalado\n'
fi
# F-41 Imagen E01: se hashean TODOS los segmentos (.E01, .E02, .EAA), no los registros.
mkdir -p "$SB/e01"; for x in E01 E02 EAA; do printf '%s' "$x" > "$SB/e01/img.$x"; done; printf 'info' > "$SB/e01/img_ewfinfo.txt"
HE_MODO=SHA256; hash_evidence "$SB/e01/img" SEGMENTOS "$SB/e01/img.E01.hash.txt" "Prueba" >/dev/null; rs=$?
chk "F-41 hash_evidence SEGMENTOS: 3 segmentos E01 (rc=$rs)" eval '[ $rs -eq 0 ] && [ "$(grep -c "^[0-9a-f]\{64\} " "$SB/e01/img.E01.hash.txt")" -eq 3 ] && grep -q "img.EAA$" "$SB/e01/img.E01.hash.txt"'
# F-42 docker y adb simulados: cada consulta registra su codigo REAL (no 0 fijo).
cat > "$SB/bin/docker" <<'EOS'
#!/bin/sh
case "$1" in
    inspect) [ "$2" = --format ] && echo sha256:img || echo '[{}]'; exit 0 ;;
    logs) echo registro; exit 0 ;; diff) exit 5 ;; top) echo 'not running' >&2; exit 1 ;; image) exit 0 ;;
esac
EOS
cat > "$SB/bin/adb" <<'EOS'
#!/bin/sh
case "$3 $4" in "shell getprop") echo propiedades; exit 0 ;; "shell date") exit 7 ;; *) exit 0 ;; esac
EOS
chmod +x "$SB/bin/docker" "$SB/bin/adb"
EVID_DIR="$SB/dk"; mkdir -p "$EVID_DIR"; DK="$SB/bin/docker"; docker_metadatos 0123456789abcdef >/dev/null 2>&1
ADB="$SB/bin/adb"; ADBV=simulado; adb_info SERIE >/dev/null 2>&1
codigo() { awk -v e="[$1]" 'index($0, e) {f=1} f && /codigo      :/ {print $3; exit}' "$LOG_DIR/Forensic_Commands.log"; }
chk "F-42 docker/adb: codigos reales (diff=$(codigo Contenedor_diff) top=$(codigo Contenedor_top) logs=$(codigo Contenedor_logs) date=$(codigo ADB_fecha) getprop=$(codigo ADB_getprop))" eval '[ "$(codigo Contenedor_diff)" = 5 ] && [ "$(codigo Contenedor_top)" = 1 ] && [ "$(codigo Contenedor_logs)" = 0 ] &&
    [ "$(codigo ADB_fecha)" = 7 ] && [ "$(codigo ADB_getprop)" = 0 ] && grep -q propiedades "$EVID_DIR"/info_getprop.txt && ! grep -q "inspect/logs/diff" "$LOG_DIR/Forensic_Commands.log"'
# F-43 Hash de la carpeta de evidencia: excluye su Forensic_Journal.log (que sigue creciendo).
hash_evidence "$EVID_DIR" DIR "$EVID_DIR/h.txt" "Prueba" >/dev/null; rj=$?
chk "F-43 Hash DIR de la evidencia sin Forensic_Journal.log (rc=$rj)" eval '[ $rj -eq 0 ] && [ -s "$EVID_DIR/Forensic_Journal.log" ] && ! grep -q "Forensic_Journal.log$" "$EVID_DIR/h.txt"'
EVID_DIR=''
# F-44 TERM durante acquire: se termina el grupo de la herramienta, se registra 130 y se sella.
( trap 'amb_cierre_senal TERM' TERM; acquire "Prueba_term" "sh" "-" -- sh -c 'echo $$ > "$1"; exec sleep 30' sh "$SB/term.pid" ) >/dev/null 2>&1 &
sp=$!; for i in $(seq 50); do [ -s "$SB/term.pid" ] && break; sleep 0.1; done
kill -TERM "$sp"; wait "$sp"; rt=$?; sleep 0.5; tp="$(cat "$SB/term.pid" 2>/dev/null)"
chk "F-44 TERM en acquire: herramienta terminada, codigo 130 y sello (rc=$rt)" eval '[ $rt -eq 130 ] && [ -n "$tp" ] && ! kill -0 "$tp" 2>/dev/null &&
    grep -q "130 (interrumpido por la senal TERM)" "$LOG_DIR/Forensic_Commands.log" && grep -q "\[Prueba_term\] \[ABORTADO\]" "$LOG_DIR/Forensic_Journal_Global.log" && grep -q "Cierre por senal TERM" "$LOG_DIR/Forensic_Seals.jsonl"'
# F-45 CTRL+C fuera de acquire: N continua; S marca INCOMPLETO el informe de hash a medias y sella.
printf 'N\n' | { amb_ctrl_c >/dev/null 2>&1; }; in=$?
printf '# informe\n' > "$SB/int.hash"
( HE_REP="$SB/int.hash"; printf 'S\n' | amb_ctrl_c ) >/dev/null 2>&1; is=$?
chk "F-45 CTRL+C fuera de acquire (N=$in S=$is)" eval '[ $in -eq 0 ] && [ $is -eq 130 ] && grep -q "INCOMPLETO" "$SB/int.hash" && grep -q "Cierre por senal INT" "$LOG_DIR/Forensic_Seals.jsonl"'
# F-46 Sin realpath -m, dest_inside_source falla CERRADO; y el entorno de prueba tiene las opciones GNU.
( realpath() { return 1; }; dest_inside_source "$SB/a" "$SB/b" ) >/dev/null 2>&1; ri=$?
chk "F-46 dest_inside_source sin realpath rechaza (rc=$ri); opciones GNU: '$(amb_faltan_gnu)'" eval '[ $ri -eq 0 ] && [ -z "$(amb_faltan_gnu)" ]'
# F-47 mark_partial documenta tambien una carpeta a medias (docker cp, adb pull).
mkdir -p "$SB/mp/copia"; printf 'x' > "$SB/mp/copia/a"; mark_partial "$SB/mp" copia "docker cp" 2 "c:/ruta" "?" >/dev/null
chk "F-47 mark_partial con carpeta" eval 'grep -q "copia/ - carpeta con 1 archivos" "$SB/mp"/copia_PARCIAL_*.txt'

# --- Limitaciones eliminadas (F-09, copia logica verificada, F-11, S-04, W-07, bloqueo entre sistemas) ---
# F-48 SHA-256 SIEMPRE: un HE_MODO heredado ("NINGUNO", "MD5") no lo evita; el menu no ofrece "sin hash"
# (una opcion invalida y fin de entrada = SHA-256); sin motor MD5 se omite solo el adicional.
h256="$(sha256sum "$SB/ev/a.bin" | cut -c1-64)"
HE_MODO=NINGUNO; hash_evidence "$SB/ev/a.bin" FILE "$SB/h1.hash" "Prueba" >/dev/null; q1=$?
HE_MODO=MD5; hash_evidence "$SB/ev/a.bin" FILE "$SB/h2.hash" "Prueba" >/dev/null; q2=$?
o="$(HE_MODO=''; printf '9\n' | hash_evidence "$SB/ev/a.bin" FILE "$SB/h3.hash" "Prueba" 2>&1)"; q3=$?
( tool_path() { case "$1" in md5sum) return 1 ;; *) command -v -- "$1" ;; esac; }; HE_MODO='SHA256 MD5'; hash_evidence "$SB/ev/a.bin" FILE "$SB/h4.hash" "Prueba" ) >/dev/null 2>&1; q4=$?
chk "F-48 SHA-256 siempre (NINGUNO=$q1 MD5=$q2 menu=$q3 sin-md5sum=$q4)" eval '[ $q1$q2$q3$q4 = 0000 ] && grep -q "^$h256 " "$SB/h1.hash" && grep -q "^$h256 " "$SB/h2.hash" &&
    grep -q "^$(md5sum "$SB/ev/a.bin" | cut -c1-32) " "$SB/h2.hash" && grep -q "^$h256 " "$SB/h3.hash" && ! grep -qi "sin hash" <<<"$o" &&
    grep -q "^$h256 " "$SB/h4.hash" && grep -q "MD5: NO DISPONIBLE" "$SB/h4.hash" && [ "$(hash_contar "$SB/h4.hash")" -eq 1 ]'
# Copia logica: nombres con espacio, salto de linea, tabulador, barra invertida, "#", "-" y un enlace duro.
LC="$SB/lc_origen"; mkdir -p "$LC/sub"
printf 'uno' > "$LC/a b.txt"; printf 'dos' > "$LC/nl"$'\n'"x"; printf 'tres' > "$LC/tab"$'\t'"x"; printf 'cuatro' > "$LC/barra\\x"
printf 'cinco' > "$LC/#almohadilla"; printf 'seis' > "$LC/-guion"; head -c 70000 /dev/urandom > "$LC/sub/bin.dat"; ln "$LC/a b.txt" "$LC/sub/enlace"
copia() { # copia <destino> [rsync simulado|-] -> salida en $SB/copia.out
    ( DEFAULT_DEST="$SB/x"; EVID_DIR=''; RS="${2:-}"
      if [ "$RS" = - ]; then tool_path() { case "$1" in rsync) return 1 ;; *) command -v -- "$1" ;; esac; }
      elif [ -n "$RS" ]; then tool_path() { case "$1" in rsync) printf '%s' "$RS" ;; *) command -v -- "$1" ;; esac; }; fi
      printf '%s\n%s\nS\n\n\n' "$LC" "$1" | discos_copia_logica ) > "$SB/copia.out" 2>&1
}
datos() { grep -c "$(printf '\t')" -- "$1"; }
# F-49 Copia COMPLETA con rsync (o tar si no hay rsync): 8 archivos del origen = 8 de la copia; listas selladas.
copia "$SB/lc_d1"; E1="$(dirname "$(ls -d "$SB"/lc_d1/*/Copia_logica/lc_origen_sha256_origen.txt)")"
chk "F-49 Copia logica COMPLETA verificada archivo a archivo ($(tool_path rsync >/dev/null && echo rsync || echo tar); $(datos "$E1/lc_origen_sha256_origen.txt") / $(datos "$E1/lc_origen_sha256_copia.txt") archivos)" eval '
    [ "$(datos "$E1/lc_origen_sha256_origen.txt")" -eq 8 ] && [ "$(grep "$(printf "\t")" "$E1/lc_origen_sha256_origen.txt")" = "$(grep "$(printf "\t")" "$E1/lc_origen_sha256_copia.txt")" ] &&
    grep -q "nl\\\\nx" "$E1/lc_origen_sha256_origen.txt" && grep -q "Copia_logica\] \[COMPLETA\] .*los 8 archivos" "$LOG_DIR/Forensic_Journal_Global.log" &&
    grep -q "8 coinciden; 0 distintos; 0 faltan" "$E1/lc_origen_comparacion.txt" && ! ls "$E1"/*_PARCIAL_* >/dev/null 2>&1 &&
    grep -q "lc_origen_sha256_origen.txt" "$LOG_DIR/Forensic_Seals.jsonl" && grep -q "lc_origen_sha256_copia.txt" "$LOG_DIR/Forensic_Seals.jsonl" &&
    [ "$(hash_contar "$E1"/lc_origen*.hash.txt)" -eq "$([ -d "$E1/lc_origen" ] && echo 8 || echo 1)" ] && ! grep -q INCOMPLETO "$E1"/lc_origen*.hash.txt'
# F-50 Lo mismo con tar (sin rsync): la lista de la copia sale del contenido del tar, sin extraerlo.
copia "$SB/lc_d2" -; E2="$(dirname "$(ls -d "$SB"/lc_d2/*/Copia_logica/lc_origen.tar)")"
chk "F-50 Copia logica con tar COMPLETA ($(datos "$E2/lc_origen_sha256_copia.txt") archivos en el tar)" eval '[ "$(datos "$E2/lc_origen_sha256_copia.txt")" -eq 8 ] &&
    [ "$(grep "$(printf "\t")" "$E2/lc_origen_sha256_origen.txt")" = "$(grep "$(printf "\t")" "$E2/lc_origen_sha256_copia.txt")" ] && [ "$(ls -A "$E2" | grep -c -v "^lc_origen\|^Forensic_Journal.log$")" -eq 0 ]'
# F-51 Copia que NO coincide (rsync simulado: un archivo cambiado, uno sin copiar, uno de mas) -> PARCIAL con cuentas y testigo.
mkdir -p "$SB/bin2"; cat > "$SB/bin2/rsync" <<'EOS'
#!/bin/sh
for a; do s="$d"; d="$a"; done
mkdir -p "$d" && cp -a "$s." "$d" && printf X >> "$d/sub/bin.dat" && rm -f -- "$d/-guion" && printf extra > "$d/extra.txt"
EOS
chmod +x "$SB/bin2/rsync"; copia "$SB/lc_d3" "$SB/bin2/rsync"; E3="$(dirname "$(ls -d "$SB"/lc_d3/*/Copia_logica/lc_origen_comparacion.txt)")"
chk "F-51 Copia distinta del origen: PARCIAL con cuentas y testigo" eval 'grep -q "Copia_logica\] \[PARCIAL\] .*8 archivos regulares en el origen; 6 coinciden, 1 distintos, 1 faltan en la copia, 1 sobran en la copia, 0 ilegibles" "$LOG_DIR/Forensic_Journal_Global.log" &&
    grep -q "^DISTINTO	sub/bin.dat" "$E3/lc_origen_comparacion.txt" && grep -q "^FALTA EN LA COPIA	-guion" "$E3/lc_origen_comparacion.txt" && grep -q "^SOBRA EN LA COPIA	extra.txt" "$E3/lc_origen_comparacion.txt" &&
    grep -q "codigo de salida: 0, pero la copia no coincide" "$E3"/lc_origen_PARCIAL_*.txt && grep -q "ADQUISICION PARCIAL" "$E3/lc_origen.hash.txt"'
# F-52 dd (F-11): relectura AUTOMATICA del origen (archivo de prueba como origen); coincide, no coincide
# (NOVERIF + testigo) y origen en vivo escribible (no verificable, sin releer). dd sigue sin conv=noerror.
RR="$SB/rr"; mkdir -p "$RR"; head -c 100000 /dev/urandom > "$RR/origen.bin"; cp "$RR/origen.bin" "$RR/ok.dd"; cp "$RR/origen.bin" "$RR/mal.dd"; printf 'Z' | dd of="$RR/mal.dd" bs=1 seek=500 conv=notrunc 2>/dev/null
( discos_releer "$RR/origen.bin" "$RR/ok.dd" RAW dd 1 "" "$RR" ok 100000 </dev/null >/dev/null 2>&1; r=$?; [ "$DR_NOTA" != "${DR_NOTA#\# VERIFICADO}" ] && exit $r; exit 9 ); d1=$?
discos_releer "$RR/origen.bin" "$RR/mal.dd" RAW dd 1 "" "$RR" mal 100000 </dev/null >/dev/null 2>&1; d2=$?
discos_releer "$RR/origen.bin" "$RR/ok.dd" RAW dd 0 "" "$RR" ok 100000 </dev/null >/dev/null 2>&1; d3=$?
chk "F-52 dd: relectura automatica (coincide=$d1 distinta=$d2 en-vivo=$d3) y sin conv=noerror" eval '[ $d1 -eq 0 ] && [ $d2 -eq 1 ] && [ $d3 -eq 2 ] && ls "$RR"/mal_PARCIAL_*.txt >/dev/null 2>&1 && ! ls "$RR"/ok_PARCIAL_* >/dev/null 2>&1 &&
    grep -q "Transferencia no verificable" "$LOG_DIR/Forensic_Journal_Global.log" && grep -q "relectura de $RR/origen.bin: NO COINCIDE" "$LOG_DIR/Forensic_Journal_Global.log" &&
    grep "acquire \"Imagen_dd\"" "$R/modulos/discos.sh" | grep -q "conv=fsync status=progress" && ! grep "acquire \"Imagen_dd\"" "$R/modulos/discos.sh" | grep -q noerror'
# F-53 S-04: en dc3dd/dcfldd/ewfacquire la relectura se pregunta con SI por defecto (Enter); N la omite y se registra.
# E01: se compara con el SHA-256 guardado que informa ewfverify -d sha256.
discos_releer "$RR/origen.bin" "$RR/ok.dd" RAW dc3dd 1 "" "$RR" ok 100000 <<<'' >/dev/null 2>&1; s1=$?
discos_releer "$RR/origen.bin" "$RR/ok.dd" RAW dcfldd 1 "" "$RR" ok 100000 <<<'N' >/dev/null 2>&1; s2=$?
printf 'SHA256 hash stored in file:\t\t%s\n' "$(sha256sum "$RR/origen.bin" | cut -c1-64)" > "$RR/e_ewfverify.txt"; : > "$RR/e.E01"
discos_releer "$RR/origen.bin" "$RR/e.E01" E01 ewfacquire 1 "" "$RR" e 100000 <<<'' >/dev/null 2>&1; s3=$?
chk "F-53 Relectura por defecto SI (dc3dd Enter=$s1, dcfldd N=$s2, E01 Enter=$s3)" eval '[ $s1 -eq 0 ] && [ $s2 -eq 2 ] && [ $s3 -eq 0 ] && grep -q "OMITIDA por el operador" "$LOG_DIR/Forensic_Journal_Global.log" &&
    grep -q "ewfverify.txt\"$" <<<"$(grep "Verificar_E01" "$R/modulos/discos.sh")" && grep -q "\"\$1\" -q -d sha256" "$R/modulos/discos.sh"'
# F-54 W-07: un diario que no admite asientos se avisa UNA vez (error estandar y pantalla), sin recursion.
( LOG_DIR="$SB/wlog"; EVID_DIR=''; mkdir -p "$LOG_DIR/Forensic_Journal_Global.log"; log_event uno; log_event dos; log_event tres ) >"$SB/w.out" 2>"$SB/w.err"; we=$?
chk "F-54 Fallo al anadir al diario: aviso unico (rc=$we)" eval '[ $we -eq 0 ] && [ "$(grep -c "no se pudo anadir un asiento" "$SB/w.err")" -eq 1 ] && [ "$(grep -c "No se puede escribir en el diario" "$SB/w.out")" -eq 1 ]'
# F-55 Bloqueo entre sistemas (Forensic_Seals.lock, creacion exclusiva): formato "linux|equipo|pid|UTC";
# uno reciente de Windows impide sellar; uno de mas de 300 s se registra, se elimina y se sella; no queda bloqueo.
L5="$SB/lk"; mkdir -p "$L5"; printf 'x\n' > "$L5/j.log"
seal_lock_get "$L5/prueba.lock"; lg=$?; lc5="$(cat "$L5/prueba.lock")"; rm -f "$L5/prueba.lock"
seal_emit "$L5" "primero" "$L5/j.log" >/dev/null 2>&1; k0=$?; [ -e "$L5/Forensic_Seals.lock" ]; k0l=$?
printf 'windows|EQUIPO-W|4242|2026-12-20T10:00:00Z\r\n' > "$L5/Forensic_Seals.lock"
AMB_SEAL_LOCK_WAIT=1 seal_emit "$L5" "bloqueado" "$L5/j.log" >/dev/null 2>"$SB/lk1.err"; k1=$?
n1="$(wc -l < "$L5/Forensic_Seals.jsonl")"
touch -d '10 minutes ago' "$L5/Forensic_Seals.lock"
AMB_SEAL_LOCK_WAIT=1 seal_emit "$L5" "tras abandonado" "$L5/j.log" >/dev/null 2>"$SB/lk2.err"; k2=$?
seal_verify "$L5" >/dev/null 2>&1; k3=$?
chk "F-55 Forensic_Seals.lock (toma=$lg sello=$k0 reciente=$k1 abandonado=$k2 verifica=$k3)" eval '[ $lg -eq 0 ] && [[ "$lc5" =~ ^linux\|.+\|$$\|[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z$ ]] && [ $k0 -eq 0 ] && [ $k0l -ne 0 ] &&
    [ $k1 -eq 1 ] && [ "$n1" -eq 1 ] && grep -q "bloqueado por otro proceso" "$SB/lk1.err" && [ $k2 -eq 0 ] && [ $k3 -eq 0 ] && [ "$(wc -l < "$L5/Forensic_Seals.jsonl")" -eq 2 ] &&
    [ ! -e "$L5/Forensic_Seals.lock" ] && grep -q "windows|EQUIPO-W|4242" "$SB/lk2.err" && grep -q "CADUCADO .*eliminado.*windows|EQUIPO-W|4242" "$LOG_DIR/Forensic_Journal_Global.log" && tail -n1 "$L5/Forensic_Seals.jsonl" | grep -q "tras abandonado \[cerrojo de sellado CADUCADO"'

# F-56 en adelante: arreglos de la revision de diciembre de 2026. Herramientas SIMULADAS en $SB/fk; sin loop ni root.
FK="$SB/fk"; mkdir -p "$FK"; G="$LOG_DIR/Forensic_Journal_Global.log"
con_falsas() { # con_falsas <funcion...>: usa las herramientas de $FK. El destino esta en el mismo disco: hay que contestar S
    ( tool_path() { if [ -x "$FK/$1" ]; then printf '%s' "$FK/$1"; else command -v -- "$1"; fi; }
      disk_of_path() { :; }; requiere_root() { :; }; check_free_space() { return 0; }
      EVID_DIR=''; DEFAULT_DEST="$SB/x"; HE_MODO=SHA256; "$@" ) 2>&1
}
marca() { wc -l < "$G"; }                       # lineas del diario antes del caso
desde() { tail -n "+$(($1 + 1))" -- "$G"; }     # lo escrito desde entonces
# F-56 Nombres: carpeta con [ ], dos nombres en el mismo segundo y "/" como origen.
D6="$SB/caso[1]"; mkdir -p "$D6"; : > "$D6/img.dd"; : > "$D6/info_getprop.txt"; : > "$D6/a_b.txt"
n1="$(nombre_unico "$D6" img.E01)"; n2="$(prefijo_unico "$D6" info)"; n3="$(nombre_unico "$D6" a_b.txt)"; : > "$D6/$n3"; n4="$(nombre_unico "$D6" a_b.txt)"
mkdir -p "$SB/or6/sub"; ln -s "$SB/or6/sub" "$SB/enlace6"
chk "F-56 Nombres unicos con [ ] y en el mismo segundo; destino dentro del origen por enlace o con /" eval '[ "$n1" != img.E01 ] && [ "$n2" != info ] && [ "$n3" != a_b.txt ] && [ "$n3" != "$n4" ] &&
    dest_inside_source /mnt/x / && dest_inside_source "$SB/enlace6/e" "$SB/or6" && ! dest_inside_source "$SB/or6b" "$SB/or6"'
# F-57 sha256_de: nada (y codigo 1) si no termina; un nombre con "\" no falsea la comparacion.
mkdir -p "$SB/v7" "$SB/v7d"; printf disco > "$SB/v7/a\\b.vmdk"; printf disco > "$SB/v7/c.vmdk"; m="$(marca)"
vm_copia_verificada "$SB/v7/a\\b.vmdk" "$SB/v7d" Archivo_VM >/dev/null 2>&1; r1=$?
( sha256sum() { return 130; }; vm_copia_verificada "$SB/v7/c.vmdk" "$SB/v7d" Archivo_VM ) >/dev/null 2>&1; r2=$?
h="$(sha256_de "$SB/noexiste")"; r3=$?
chk "F-57 Hash que no termina = SIN VERIFICAR, nunca distinto ($r1 $r2 $r3)" eval '[ $r1 -eq 0 ] && [ $r2 -eq 2 ] && [ $r3 -ne 0 ] && [ -z "$h" ] && ! desde "$m" | grep -q "NO COINCIDE" && desde "$m" | grep -q "\[NO_VERIFICADO\]"'
# F-58 Logs de dc3dd, dcfldd y ewfacquire (texto real de cada una): hash y sectores ilegibles.
hx="$(printf x | sha256sum | cut -c1-64)"
printf 'command line: dc3dd if=/dev/x of=/e/%064d/x.dd\n   32768 sectors in\n   8 bad sectors replaced by zeros\n   %s (sha256)\n' 7 "$hx" > "$SB/dc.log"
printf 'Total (sha256): %s\n' "$hx" > "$SB/df.log"
printf 'Errors reading device:\n\ttotal number: 2\n\tat sector(s): 20000 - 20064 number: 64 (offset: 0x9c4000 of size: 32768)\n\tat sector(s): 30016 - 30080 number: 64 (offset: 0xea8000 of size: 32768)\n' > "$SB/ew.log"
printf '   32768 sectors in\n   0 bad sectors replaced by zeros\n' > "$SB/bien.log"; printf 'Errors reading device:\n\tformato nuevo\n' > "$SB/raro.log"
chk "F-58 Hash y sectores ilegibles segun el log" eval '[ "$(discos_hash_log "$SB/dc.log")" = "$hx" ] && [ "$(discos_hash_log "$SB/df.log")" = "$hx" ] && [ "$(discos_sectores_malos "$SB/dc.log")" = 8 ] &&
    [ "$(discos_sectores_malos "$SB/ew.log")" = 128 ] && [ -z "$(discos_sectores_malos "$SB/bien.log")" ] && [ "$(discos_sectores_malos "$SB/raro.log")" = "?" ]'
# F-59 Copia logica con la lista de hashes cortada: SIN VERIFICAR, no COMPLETA.
mkdir -p "$SB/lc9"; printf x > "$SB/lc9/a"; m="$(marca)"
cortada() { discos_lista_sha256() { return 130; }; discos_copia_logica; }
printf '%s\n%s\nS\n\n\n' "$SB/lc9" "$SB/d59" | con_falsas cortada > "$SB/59.out"
chk "F-59 Lista SHA-256 cortada: la copia logica queda SIN VERIFICAR" eval '! desde "$m" | grep -q "\[COMPLETA\]" && desde "$m" | grep -q "SIN VERIFICAR" && ls "$SB"/d59/*/Copia_logica/lc9_PARCIAL_*.txt >/dev/null 2>&1'
# F-60 Carpeta de una VM: conserva Snapshots/ y dice que falta un disco citado que esta en otro sitio.
V="$SB/MiVM"; mkdir -p "$V/Snapshots"; for x in MiVM.vdi MiVM.nvram "Snapshots/{aa}.vdi" Snapshots/estado.sav; do printf '%s' "$x" > "$V/$x"; done
printf '<HardDisk uuid="{1}" location="MiVM.vdi"/>\n<HardDisk uuid="{2}" location="/otro/datos.vdi"/>\n' > "$V/MiVM.vbox"; m="$(marca)"
printf '%s\n%s\nS\n\n\n' "$V" "$SB/d60" | con_falsas vm_copiar_archivos > "$SB/60.out"; E6="$(ls -d "$SB"/d60/*/VM_MiVM 2>/dev/null)"
chk "F-60 VM con subcarpetas: nombres y estructura conservados y disco externo avisado" eval '[ "$(ls "$E6/Snapshots" | grep -c "\(vdi\|sav\)$")" -eq 2 ] && [ -f "$E6/MiVM.vdi" ] && [ -f "$E6/MiVM.nvram" ] && [ -f "$E6/MiVM.vbox" ] &&
    ( cd "$SB/v7d" && : > z.vmdk && [ "$(vm_nombre_copia . z.vmdk)" != z.vmdk ] ) &&
    desde "$m" | grep -q "OMITIDO.*otro/datos.vdi" && desde "$m" | grep "Copia de archivos de VM" | grep -q PARCIAL'
# F-68 La pregunta de un CTRL+C durante la copia no se puede contestar con los nombres que quedan.
Q="$SB/cinco"; mkdir -p "$Q"; for x in 1 2 3 4 5; do echo $x > "$Q/m$x.vmem"; done; m="$(marca)"
pregunta() { vm_copia_verificada() { IFS= read -r _; cp -- "$1" "$2/"; }; vm_copiar_archivos; }
printf '%s\n%s\nS\n\n\n\n\n\n\n\n' "$Q" "$SB/d68" | con_falsas pregunta > "$SB/68.out"
chk "F-68 Copia de una VM: una pregunta a mitad no se come los archivos que faltan" eval '[ "$(ls "$SB"/d68/*/VM_cinco/*.vmem | wc -l)" -eq 5 ] && desde "$m" | grep "Copia de archivos de VM" | grep -q "EXITO.*5 archivos"'
# F-69 Lo que falta en la copia de una VM: disco homonimo de otro almacen, disco fisico y carpeta ilegible.
otra_vm() { local q="$SB/$1"; mkdir -p "$q"; printf disco > "$q/srv.vmdk"; printf 'scsi0:0.fileName = "srv.vmdk"\n%s\n' "$2" > "$q/srv.vmx"; [ -z "$3" ] || printf '# Disk DescriptorFile\nRW 2048 FLAT "%s" 0\n' "$3" > "$q/fis.vmdk"; }
copia_vm() { local m; m="$(marca)"; printf '%s\n%s\nS\n\n\n' "$SB/$1" "$SB/d$1" | con_falsas "${2:-vm_copiar_archivos}" >/dev/null; desde "$m" | grep -o 'OMITIDO.*NO copiado [^ ]*\|\[PARCIAL\].*Copia de archivos\|\[EXITO\].*Copia de archivos' | sed 's/\].*copiado /=/; s/\].*//; s/^\[//' | tr '\n' ' '; }
ilegible() { find() { command find "$@"; case "$*" in *'-type f -print0') return 1 ;; esac; }; vm_copiar_archivos; }
otra_vm v69a 'scsi0:1.fileName = "/vmfs/volumes/ds2/srv/srv.vmdk"' ''; otra_vm v69b 'scsi0:1.fileName = "fis.vmdk"' /dev/sdz9; otra_vm v69c 'scsi0:1.fileName = "fis.vmdk"' '\\.\PhysicalDrive9'; otra_vm v69d 'ide1:0.fileName = "/dev/sr0"' ''
r="$(copia_vm v69a)|$(copia_vm v69b)|$(copia_vm v69c)|$(copia_vm v69d)|$(copia_vm v69d ilegible)"
chk "F-69 Copia de una VM: $r" [ "$r" = 'OMITIDO=/vmfs/volumes/ds2/srv/srv.vmdk PARCIAL |OMITIDO=/dev/sdz9 PARCIAL |OMITIDO=\\.\PhysicalDrive9 PARCIAL |EXITO |OMITIDO=alguna PARCIAL ' ]
# F-61 libvirt: el snapshot externo arrastra su disco base; el volumen de bloque se declara no copiado.
K="$SB/kvm"; mkdir -p "$K"; printf 'QFI\373\0\0\0\3' > "$K/base.qcow2"; head -c 100 /dev/zero >> "$K/base.qcow2"
{ printf 'QFI\373\0\0\0\3\0\0\0\0\0\0\0\110\0\0\0\012'; head -c 52 /dev/zero; printf 'base.qcow2'; } > "$K/snap1.qcow2"
cat > "$FK/virsh" <<EOS
#!/bin/sh
case "\$1" in domstate) echo 'shut off';; dumpxml) echo '<domain/>';; --version) echo 11;;
domblklist) printf ' Type    Device   Target   Source\n------------------------------------------------\n file    disk     vda      $K/snap1.qcow2\n block   disk     vdb      /dev/vg0/datos\n file    cdrom    sda      -\n';; esac
EOS
chmod +x "$FK/virsh"; m="$(marca)"; printf '%s\n%s\n\n' VMK "$SB/d61" | con_falsas vm_libvirt_discos > "$SB/61.out"; E6="$(ls -d "$SB"/d61/*/VM_VMK 2>/dev/null)"
chk "F-61 libvirt: disco base del snapshot copiado y volumen de bloque declarado" eval '[ -f "$E6/snap1.qcow2" ] && [ -f "$E6/base.qcow2" ] && desde "$m" | grep -q "OMITIDO.*vg0/datos" && desde "$m" | grep "Copia de discos de la VM" | grep -q PARCIAL'
# F-62 Conversion: hash del origen cortado = NO_VERIFICADO; RAW mas corto que el disco virtual = PARCIAL.
cat > "$FK/qemu-img" <<'EOS'
#!/bin/sh
case "$1" in info) echo 'virtual size: 4 KiB (4096 bytes)';; convert) for a; do o="$a"; done; head -c "$(cat "$0.tam")" /dev/zero > "$o";; *) echo 'qemu-img version 9';; esac
EOS
chmod +x "$FK/qemu-img"; printf disco > "$SB/d.vmdk"
echo 4096 > "$FK/qemu-img.tam"; m="$(marca)"; printf '%s\n%s\nS\n\n' "$SB/d.vmdk" "$SB/d62a" | con_falsas vm_convertir > "$SB/62a.out"; a1="$(desde "$m")"
conv_cortada() { sha256_de() { return 1; }; vm_convertir; }
m="$(marca)"; printf '%s\n%s\nS\n\n' "$SB/d.vmdk" "$SB/d62b" | con_falsas conv_cortada > "$SB/62b.out"; a2="$(desde "$m")"
echo 1000 > "$FK/qemu-img.tam"; m="$(marca)"; printf '%s\n%s\nS\n\n' "$SB/d.vmdk" "$SB/d62c" | con_falsas vm_convertir > "$SB/62c.out"; a3="$(desde "$m")"
chk "F-62 Conversion: normal, hash cortado y RAW corto" eval 'grep -q "no cambio durante la conversion" <<<"$a1" && ! grep -q "ESTADO" "$SB"/d62a/*/*/*.raw.hash.txt &&
    grep -q "NO se pudo comprobar" <<<"$a2" && ! grep -q "no cambio durante" <<<"$a2" && grep -q "\[PARCIAL\].*4096" <<<"$a3" && grep -q "PARCIAL" "$SB"/d62c/*/*/*.raw.hash.txt'
# F-63 Contenedor en pausa y terminal cerrado durante la exportacion: se reanuda.
cat > "$FK/docker" <<EOS
#!/bin/sh
case "\$1" in inspect) echo running;; pause) echo pausado > "$SB/dk.estado";; unpause) echo reanudado > "$SB/dk.estado";; export) sleep 15;; --version) echo Docker 1;; esac
EOS
chmod +x "$FK/docker"; mkdir -p "$SB/dk"
( EVID_DIR="$SB/dk"; DK="$FK/docker"; trap 'amb_cierre_senal HUP' HUP; docker_exportar 0123456789abcdef <<<'S' ) >/dev/null 2>&1 & p=$!
i=0; while [ ! -s "$SB/dk.estado" ] && [ $i -lt 100 ]; do sleep 0.1; i=$((i + 1)); done; sleep 1; kill -HUP $p; wait $p 2>/dev/null
chk "F-63 Cierre del terminal con el contenedor en pausa: $(cat "$SB/dk.estado")" eval '[ "$(cat "$SB/dk.estado")" = reanudado ]'
# F-64 adb pull: completo con enlaces, carpeta sin permiso con codigo 0, y parada en un archivo ilegible.
cat > "$FK/adb" <<'EOS'
#!/bin/sh
c="$(cat "$0.caso")"
[ "$1" = -s ] && shift 2
case "$1" in
shell) case "$2" in ls*) echo listado;; *find*) [ "$c" = sinfind ] && { printf '\nsh: find: not found\n\nAMB_FIN\n'; exit 0; }; echo 3; echo 2; [ "$c" = carpeta ] && echo 'find: /sdcard/x: Permission denied'; [ "$c" = cortado ] || echo AMB_FIN;; esac ;;
pull) for a; do o="$a"; done; mkdir -p "$o/r"; echo 1 > "$o/r/1"; [ "$c" = para ] && exit 1; echo 2 > "$o/r/2"; echo 3 > "$o/r/3"; [ "$c" = sigue ] && echo 1 > "$o/r/enlace" ;;
*) echo 'Android Debug Bridge version 1.0.41';; esac
exit 0
EOS
chmod +x "$FK/adb"; un_pull() { EVID_DIR="$SB/ad_$1"; mkdir -p "$EVID_DIR"; ADB="$FK/adb"; ADBV=falso; echo "$1" > "$FK/adb.caso"; adb_pull SERIE; }
for c in completo carpeta para cortado sinfind sigue; do m="$(marca)"; printf '/sdcard/x\n' | con_falsas un_pull $c > "$SB/64_$c.out"; { printf '== '; desde "$m" | grep 'ADB pull de' | grep -o '\[\(EXITO\|PARCIAL\|NO_VERIFICADO\|AVISO\|INFO\)\]' | tr -d '\n'; } ; done > "$SB/64.res"
chk "F-64 adb pull: $(cat "$SB/64.res")" eval '[ "$(cat "$SB/64.res")" = "== [INFO][EXITO]== [INFO][PARCIAL]== [INFO][PARCIAL]== [INFO][NO_VERIFICADO]== [NO_VERIFICADO]== [INFO][NO_VERIFICADO]" ] &&
    [ "$(grep -l "ESTADO: NO VERIFICADO" "$SB"/ad_*/*.hash.txt | wc -l)" -eq 3 ] && [ "$(grep -l "MOTIVO:" "$SB"/ad_*/*.hash.txt | wc -l)" -eq 3 ] && ls "$SB"/ad_carpeta/*_PARCIAL_*.txt "$SB"/ad_para/*_PARCIAL_*.txt >/dev/null 2>&1'
# F-65 Volcado de RAM: AVML simulado devuelve 0 con menos bytes que la memoria. NO lee la memoria.
printf '#!/bin/sh\ncase "$1" in --*|-*) echo avml 0;; *) echo corto > "$1";; esac\n' > "$FK/avml"; chmod +x "$FK/avml"; m="$(marca)"
# El mawk antiguo imprime 1.6384e+10 con "print": la comparacion con el volcado no puede depender de eso.
printf '#!/bin/sh\ncase "$1" in *"print \\$2*1024"*) echo 1.6384e+10;; *) exec %s "$@";; esac\n' "$(command -v awk)" > "$FK/awk"; chmod +x "$FK/awk"
# Si /tmp no esta en el disco de la raiz no se pregunta por el mismo disco y la S es el nombre del volcado.
printf '1\n%s\nS\n\n\n\n' "$SB/d65" | con_falsas modulo_ram > "$SB/65.out"
chk "F-65 Volcado de RAM mas pequeno que la memoria: PARCIAL" eval 'desde "$m" | grep -q "\[PARCIAL\].*INCOMPLETO" && ls "$SB"/d65/*/*/*_PARCIAL_*.txt >/dev/null 2>&1 && ! desde "$m" | grep -q "Volcado de RAM completado"'
# F-66 Un archivo de la evidencia que se llama como el informe de hash tambien se hashea.
mkdir -p "$SB/c66"; echo 1 > "$SB/c66/a"; echo 2 > "$SB/c66/c66.hash.txt"; HE_MODO=SHA256; hash_evidence "$SB/c66" DIR "$SB/c66.hash.txt" P >/dev/null 2>&1; r=$?
chk "F-66 El informe de hash se excluye a si mismo, no a su homonimo" eval '[ $r -eq 0 ] && [ "$(hash_contar "$SB/c66.hash.txt")" -eq 2 ]'
# F-67 Lineas del diario posteriores al ultimo sello: se avisa sin dar error.
L7="$SB/s67"; mkdir -p "$L7"; echo uno > "$L7/j.log"; seal_emit "$L7" "Prueba" "$L7/j.log" >/dev/null 2>&1; echo dos >> "$L7/j.log"; o1="$(seal_verify "$L7" 2>&1)"; v1=$?
seal_emit "$L7" "Cierre de la sesion" "$L7/j.log" >/dev/null 2>&1; echo '[x] Sello encadenado n.2 emitido' >> "$L7/j.log"; o2="$(seal_verify "$L7" 2>&1)"; v2=$?
chk "F-67 verificar_sellos avisa de lo que quedo sin sellar" eval '[ $v1 -eq 0 ] && [ $v2 -eq 0 ] && grep -q "no es de cierre" <<<"$o1" && grep -q "1 linea(s) posteriores" <<<"$o1" && ! grep -q "\[NOTA\]" <<<"$o2"'

# F-70 LiME en el inventario: el .ko del kernel en marcha sale con su SHA-256; el de otro kernel no cuenta.
T70="$SB/h70"; mkdir -p "$T70/lime"; echo modulo > "$T70/lime/lime-$(uname -r).ko"; echo otro > "$T70/lime/lime-0.0.0-otro.ko"
( AMB_TOOLS="$T70"; AMB_TOOL_LIST="lime dd"; tools_inventory; cp -- "$TOOLS_INV" "$SB/70.txt"; verificacion_arranque > "$SB/70.out"; rm -f -- "$T70/lime/lime-$(uname -r).ko"; tool_path lime > "$SB/70.no" ) >/dev/null 2>&1
# El modulo de RAM pasa ese mismo .ko a insmod (insmod, rmmod y lsmod simulados: no carga nada ni lee la memoria).
echo modulo > "$T70/lime/lime-$(uname -r).ko"; mkdir -p "$T70/bin"; printf '#!/bin/sh\nexit 1\n' | tee "$T70/bin/rmmod" > "$T70/bin/lsmod"
printf '#!/bin/sh\nprintf "%%s\\n" "$1" > "%s"\np="${2#path=?}"; echo corto > "${p%%%%?}"\n' "$SB/70.ko" > "$T70/bin/insmod"; chmod +x "$T70/bin/"*
( AMB_TOOLS="$T70"; PATH="$T70/bin:$PATH"; disk_of_path() { :; }; requiere_root() { :; }; check_free_space() { return 0; }; EVID_DIR=''; DEFAULT_DEST="$SB/x"; HE_MODO=SHA256; printf '2\n%s\nS\n\n\n\n' "$SB/d 70" | modulo_ram ) > "$SB/70r.out" 2>&1
chk "F-70 LiME en el inventario y en la revision inicial, y es el que carga el modulo de RAM" eval 'grep -qF "lime | MEDIO DEL EXAMINADOR | $T70/lime/lime-$(uname -r).ko | " "$SB/70.txt" && grep -q "$(echo modulo | sha256sum | cut -d" " -f1)" "$SB/70.txt" && grep -q "OK.*lime " "$SB/70.out" && [ ! -s "$SB/70.no" ] && [ "$(cat "$SB/70.ko")" = "$T70/lime/lime-$(uname -r).ko" ] && grep -rqx corto "$SB/d 70"'
# F-71 Relanzar con sudo conserva las variables documentadas (sudo simulado; se entra por la rama sin root).
mkdir -p "$SB/b71"; printf '#!/bin/sh\necho "$1"\n' > "$SB/b71/sudo"; chmod +x "$SB/b71/sudo"
o="$( eval "$(declare -f comprobar_root | sed -e 's/\[ -t 0 \]/true/')"; id() { echo 1000; }; confirmar() { return 0; }; unset AMB_NO_SUDO; PATH="$SB/b71:$PATH"; comprobar_root 2>/dev/null | tail -n1 )"
chk "F-71 sudo conserva FORENSIC_LANG, NO_COLOR, EVID_ROOT y AMB_SEAL_LOCK_WAIT" eval '[ "$(grep -oE "=.*" <<<"$o")" = "=FORENSIC_LANG,NO_COLOR,EVID_ROOT,AMB_SEAL_LOCK_WAIT" ]'

# F-72 Verificar una copia comprueba la copia y no el original, que sigue en su sitio.
B72="$SB/b 72"; O72="$B72/Evidencias/C1"; mkdir -p "$O72/Logs" "$O72/EV" "$B72/Logs"; echo diario > "$O72/Logs/Forensic_Journal_Global.log"; echo orden > "$O72/Logs/Forensic_Commands.log"; echo ev > "$O72/EV/Forensic_Journal.log"; echo raiz > "$B72/Logs/Forensic_Journal_Global.log"
s72() { seal_emit "$1/Evidencias/C1/Logs" "$2" "$1/Evidencias/C1/Logs/Forensic_Journal_Global.log" "$1/Evidencias/C1/Logs/Forensic_Commands.log" "$1/Evidencias/C1/EV/Forensic_Journal.log" "$1/Logs/Forensic_Journal_Global.log" >/dev/null 2>&1; }
m72=''; n72=0; c72() { # c72 <caso> <rc esperado> <texto esperado o -> <carpeta> [remapeo]
    local r; o="$(seal_verify "$4" "${5:-}" 2>&1)"; r=$?; n72=$((n72 + 1)); { [ "$r" = "$2" ] && { [ "$3" = - ] || grep -qF -- "$3" <<<"$o"; }; } || m72="$m72 $1"; }
s72 "$B72" "uno"; s72 "$B72" "Cierre de la sesion"
c72 original 0 CORRECTO "$O72/Logs"; grep -q NOTA <<<"$o" && m72="$m72 nota_de_mas"
cp -r "$O72" "$SB/c72"; c72 copia_integra 0 "se han comprobado los archivos de $SB/c72/" "$SB/c72/Logs"; grep -qF "$B72/Logs/Forensic_Journal_Global.log no esta en la carpeta del caso" <<<"$o" || m72="$m72 fuera_sin_avisar"
c72 remapeo_inutil 0 "no coincide con ninguna ruta sellada" "$SB/c72/Logs" "/otro/=/x/"
c72 remapeo_sin_igual 2 "No se ha comprobado nada" "$SB/c72/Logs" "$O72/"; c72 remapeo_sin_antiguo 2 "No se ha comprobado nada" "$SB/c72/Logs" "=$SB/c72/"
bash "$R/verificar_sellos.sh" "$SB/c72/Logs" a=b sobra >/dev/null 2>&1; [ $? = 2 ] || m72="$m72 argumento_de_mas"
echo orxen > "$SB/c72/Logs/Forensic_Commands.log"; c72 copia_alterada 1 "$SB/c72/Logs/Forensic_Commands.log han CAMBIADO" "$SB/c72/Logs"; c72 alterada_remapeo_inutil 1 CAMBIADO "$SB/c72/Logs" "/otro/=/x/"; c72 alterada_remapeo 1 CAMBIADO "$SB/c72/Logs" "$O72/=$SB/c72/"
echo orden > "$SB/c72/Logs/Forensic_Commands.log"; echo eX > "$SB/c72/EV/Forensic_Journal.log"; c72 evidencia_alterada 1 "$SB/c72/EV/Forensic_Journal.log han CAMBIADO" "$SB/c72/Logs"
rm -f "$SB/c72/EV/Forensic_Journal.log"; c72 falta_en_la_copia 1 "no se encuentra $SB/c72/EV/Forensic_Journal.log" "$SB/c72/Logs"
cp -r "$B72" "$SB/t72"; c72 todo_integro 0 CORRECTO "$SB/t72/Evidencias/C1/Logs"; grep -q "no esta en la carpeta" <<<"$o" && m72="$m72 raiz_fuera"
echo raix > "$SB/t72/Logs/Forensic_Journal_Global.log"; c72 raiz_alterada 1 "$SB/t72/Logs/Forensic_Journal_Global.log han CAMBIADO" "$SB/t72/Evidencias/C1/Logs"; echo raiz > "$SB/t72/Logs/Forensic_Journal_Global.log"
s72 "$SB/t72" "Cierre tras copiar"; rm -rf "$B72"; c72 falta_el_de_fuera 1 "no se encuentra $B72/Logs/Forensic_Journal_Global.log" "$SB/c72/Logs"; grep -q "no esta en la carpeta" <<<"$o" && m72="$m72 nota_falsa"
c72 cadena_continuada 0 CORRECTO "$SB/t72/Evidencias/C1/Logs"; o="$(cd "$SB/t72/Evidencias" && seal_verify C1/Logs 2>&1)" || m72="$m72 ruta_relativa"
echo diariX > "$SB/t72/Evidencias/C1/Logs/Forensic_Journal_Global.log"; c72 continuada_alterada 1 CAMBIADO "$SB/t72/Evidencias/C1/Logs"
# Un sello sin ningun registro de nombre fijo, con el archivo en una subcarpeta (como F-19 en Windows).
mkdir -p "$SB/u72/sub"; echo equis > "$SB/u72/sub/x.dat"; seal_emit "$SB/u72" "Cierre de la sesion" "$SB/u72/sub/x.dat" >/dev/null 2>&1; cp -r "$SB/u72" "$SB/w72"
c72 subcarpeta 0 CORRECTO "$SB/u72"; c72 subcarpeta_copia 0 "los archivos de $SB/w72/" "$SB/w72"; echo equiz > "$SB/w72/sub/x.dat"; c72 subcarpeta_alterada 1 "$SB/w72/sub/x.dat han CAMBIADO" "$SB/w72"
rm -f "$SB/w72/sub/x.dat"; c72 subcarpeta_falta 1 "no se encuentra" "$SB/w72"; rm -f "$SB/u72/sub/x.dat"; c72 subcarpeta_original_falta 1 "no se encuentra $SB/u72/sub/x.dat" "$SB/u72"
chk "F-72 Verificar una copia comprueba la copia, no el original ($n72 casos; fallos:[$m72 ])" [ -z "$m72" ]

# F-30 Sesion completa no interactiva (idioma, caso, entorno, inventario, sellos, salida).
# Si no se es root, AMB_NO_SUDO evita relanzar con sudo.
out="$(printf '1\nCASO-T\nEV-T\nTester\n8\n\n0\n' | EVID_ROOT="$SB/Evid" AMB_NO_SUDO=1 bash "$R/ambardfir.sh" 2>&1)"; rc=$?
LD="$SB/Evid/CASO-T/Logs"
chk "F-30 Sesion completa: sale con 0 y deja diario, inventario y sellos" eval '[ $rc -eq 0 ] && [ -s "$LD/Forensic_Journal_Global.log" ] &&
    ls "$LD"/Herramientas_SHA256_*.txt >/dev/null 2>&1 && [ "$(wc -l < "$LD/Forensic_Seals.jsonl")" -ge 2 ]'
bash "$R/verificar_sellos.sh" "$LD" >/dev/null; v=$?
chk "F-31 Sellos de la sesion completa verifican" eval '[ $v -eq 0 ]'
# F-32 Entrada agotada en el menu: no hay bucle infinito, se cierra y sella.
out="$(printf '1\nCASO-E\nEV\nT\n' | EVID_ROOT="$SB/Evid" AMB_NO_SUDO=1 timeout 60 bash "$R/ambardfir.sh" 2>&1)"; rc=$?
chk "F-32 Fin de entrada cierra la sesion (rc=$rc)" eval '[ $rc -eq 0 ] && grep -q "Cierre de la sesion" "$SB/Evid/CASO-E/Logs/Forensic_Seals.jsonl"'

printf '\nResultado: %s pasan, %s fallan  (sistema: %s; bash %s)\n' "$pass" "$fail" "$(. /etc/os-release 2>/dev/null; printf '%s' "${PRETTY_NAME:-?}")" "$BASH_VERSION"
[ "$fail" -eq 0 ]

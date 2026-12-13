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
# F-10 hash_evidence con opcion "4 = sin hash" desde la entrada.
HE_MODO=''; printf '4\n' | { hash_evidence "$SB/ev/a.bin" FILE "$SB/n.hash" "Prueba" >/dev/null; }
chk "F-10 Opcion sin hash no genera informe y se registra" eval '[ ! -e "$SB/n.hash" ] && grep -q "\[HASH\] \[OMITIDO\]" "$LOG_DIR/Forensic_Journal_Global.log"'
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
o1="$(lsblk() { case "$*" in *-nrs*) printf 'vg-lv sda2\nsda2 sda\nsda \n' ;; *) return 1 ;; esac; }; disk_roots_dev /dev/mapper/vg-lv)"
o2="$(lsblk() { case "$*" in *-nrs*) printf 'md0 sda2\nsda2 sda\nsda \nmd0 sdb1\nsdb1 sdb\nsdb \n' ;; *) return 1 ;; esac; }; disk_roots_dev /dev/md0)"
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

# F-48 pedir_destino: un destino DENTRO de la carpeta de origen se rechaza sin crear nada en ella.
mkdir -p "$SB/orig_dir"; printf 'x' > "$SB/orig_dir/a"
printf '%s\nS\n0\n' "$SB/orig_dir/dentro/sub" | { pedir_destino dvar "$SB/x" Prueba AVISAR "$SB/orig_dir" >/dev/null 2>&1; }; pd=$?
chk "F-48 Destino dentro del origen: rechazado sin crear carpeta (rc=$pd)" eval '[ $pd -eq 1 ] && [ ! -e "$SB/orig_dir/dentro" ]'
# F-49 Hash interrumpido en la copia verificada de VM: NO_VERIFICADO, no "NO COINCIDE".
mkdir -p "$SB/vmc"; printf 'disco' > "$SB/vmc/d.vmdk"; mkdir -p "$SB/vmcd"
( sha256sum() { return 130; }; vm_copia_verificada "$SB/vmc/d.vmdk" "$SB/vmcd" "Disco_VM" ) >/dev/null 2>&1; vh=$?
chk "F-49 Hash interrumpido en copia de VM: sin verificar, no discrepancia (rc=$vh)" eval '[ $vh -eq 1 ] &&
    grep -q "\[Disco_VM\] \[NO_VERIFICADO\]" "$LOG_DIR/Forensic_Journal_Global.log" && ! grep -q "d.vmdk.*NO COINCIDE" "$LOG_DIR/Forensic_Journal_Global.log"'
# F-50 Tras acquire se restaura el manejador de CTRL+C de la sesion (AMB_INT_TRAP).
ti="$( AMB_INT_TRAP='amb_ctrl_c'; trap -- "$AMB_INT_TRAP" INT; acquire "Prueba_trap" "sh" "-" -- true >/dev/null 2>&1; trap -p INT )"
chk "F-50 CTRL+C de la sesion restaurado tras acquire ($ti)" eval '[[ "$ti" == *amb_ctrl_c* ]]'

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

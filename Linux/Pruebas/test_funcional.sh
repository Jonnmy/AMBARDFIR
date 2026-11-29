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

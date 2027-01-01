> **Qué es esto:** el informe de la revisión de seguridad y control de calidad de la primera auditoría, hecha sobre la v3.0.
>
> **Quién lo escribió:** Claude, de Anthropic, el 15/11/2026, con Claude Code y dentro del propio proyecto. No es una auditoría independiente.
>
> **Términos del texto:** «agente 3» es esta misma revisión, «scratchpad» es su carpeta temporal y «el encargo», las instrucciones que recibió.
>
> Se conserva como se escribió, porque es el registro original de la revisión y los códigos de hallazgo del repositorio remiten a él. Los números de línea son los del código de aquel momento, así que no coinciden con la versión actual. Las rutas, el nombre del equipo y los usuarios están anonimizados. Lo que se arregló de aquí está resumido en [INFORME_AUDITORIA.md](../INFORME_AUDITORIA.md).

# Informe del agente 3 - Seguridad y control de calidad (AMBARDFIR v3.0)

Fecha de ejecucion: 2026-11-15. Alcance: virtualizacion (VirtualBox, VMware, Hyper-V, QEMU), barrido de seguridad del .bat, terceros y pruebas seguras.
Ningun archivo del proyecto fue modificado. Todo lo creado esta en `...\scratchpad\qa\` (ruta completa: `<scratchpad>\qa\`).

Metodo y limites. El .bat (16 353 lineas) se leyo de forma dirigida (Grep + lectura de las zonas de escritura/alteracion, sanitizacion, WB, QEMU, consolidacion Hyper-V, hash de originales). No se leyo cada linea de los 7 800 lineas de virtualizacion. Las funciones de VirtualBox, VMware y Hyper-V NO pudieron ejecutarse de verdad: el equipo no tiene ninguno de los tres (el propio arranque lo reporta "No detectado / No habilitado"), de modo que su estado es "no verificable dinamicamente" salvo lo que se probo con datos sinteticos.

---------------------------------------------------------------------------
## 1. Hallazgos

Escala: CRITICO / ALTO / MEDIO / BAJO / INFORMATIVO. No hay CRITICO. Un hallazgo ALTO.

### S-01 ALTO - Inyeccion de codigo PowerShell por nombre de archivo de la VM examinada (sonda de quiescencia VMware)
- Archivo: `AMBARDFIR.bat:10458` y `:10462` (`:VMWARE_PROBE_QUIESCENT`, llamada desde 9069 y 10234).
- Evidencia: `powershell -NoProfile -Command "try{$s=[IO.File]::Open('%%~fE','Open','Read','Read');...`
- Causa raiz: la ruta del extent `-sNNN.vmdk` / `-flat.vmdk` (dato procedente de la evidencia) se incrusta sin duplicar `'` dentro de un literal de comillas simples de PowerShell. Un nombre de archivo es valido en NTFS con `'`, `+`, `$`, `(`, `)`.
- Impacto: ejecucion de codigo con los privilegios del operador (normalmente elevado) al seleccionar una VM con un extent de nombre malicioso. Un nombre legitimo con apostrofo (`O'Brien-s001.vmdk`) hace fallar la sonda, que lo toma por "ocupado": se declara "no se pudo confirmar quiescente" y, en `VMWARE_ORIGINALS_INTEGRITY`, se omite el hash de los originales (se emite solo la referencia tamano+mtime).
- Verificacion realizada: prueba T-10 con una replica literal de esa linea en un .cmd propio (no se ejecuto el flujo real, que exige VMware). `ev'+$(Set-Content marker_inyeccion.txt PWN)+'il-s001.vmdk` creo el marcador; `O'Brien-s001.vmdk` dio errorlevel 1 y `normal-s001.vmdk` errorlevel 0.
- Recomendacion: no interpolar rutas en `-Command`. Pasar la ruta por variable de entorno (`$env:AMBAR_P`) o por un .ps1 con `param([string]$Ruta)` y `-File`; como minimo `!_p:'=''!` (ya usado en 10740, 11226, 16295). Aplicar la misma regla a las demas incrustaciones (S-02).
- Como verificar: repetir T-10 contra el flujo real con un extent de nombre `a'b-s001.vmdk` y comprobar que la sonda devuelve el resultado correcto.

### S-02 MEDIO - Misma clase de fallo en otros literales PowerShell con rutas/nombres sin escapar
- `AMBARDFIR.bat:12446-12449` (script generado de consolidacion Hyper-V): `$disksDir = '!HV_DISKS_DIR!'`, `$workDir`, `$consDir`, `$consPrefix`. Las rutas derivan del destino que escribe el operador y del caso. El script se ejecuta con `-ExecutionPolicy Bypass` (12597). Los nombres de VM si se escapan (`_PS`, 11226/12808/12882), pero estas rutas no.
- `:13683` (`$p='!dk_nav_path!'`) y `:14247` (`$p='!adb_nav_path!'`): rutas de contenedor Docker o de dispositivo Android, el operador las teclea tras ver el listado del dispositivo.
- `:155` (auto-elevacion): `Start-Process -FilePath '%~f0'` falla si la ruta del toolkit contiene `'`.
- Evidencia/prueba T-11: `$disksDir = 'C:\Casos\O'Brien\HyperV\Disks'` da error de analisis ("Falta la cadena en el terminador"); `'C:\Casos\x'; Write-Output INYECTADO; '\HyperV\Disks'` analiza sin errores (inyeccion posible).
- Impacto: la consolidacion Hyper-V falla en destinos con apostrofo; con un destino crafteado hay ejecucion de codigo, pero el atacante seria el propio operador (por eso MEDIO y no ALTO).
- Recomendacion: la de S-01. Generar el .ps1 con `param()` y pasar rutas por argumento.

### S-03 MEDIO - Un `!` en la ruta del toolkit enruta en silencio las evidencias y los logs a otra carpeta
- Archivo: `AMBARDFIR.bat:171-172, 222` (`set "SYS_DIR=%~dp0Sistema"` con delayed expansion activa).
- Evidencia (T-08): copia en `...\esp\Dir con !bang! y exclamacion\Windows\`; el arranque dio "Modulo de control CTRL+C: No encontrado" y creo `...\esp\Dir con  y exclamacion\Evidencias` (carpeta hermana distinta, sin `!bang!`). Con la ruta sin `!` (apostrofo, parentesis, `&`, tilde, `^`, enie) todo fue correcto (T-08).
- Causa raiz: `!bang!` se expande como variable inexistente al asignar `SYS_DIR`/`EVID_ROOT`. Hyper-V si detecta este caso para destinos (`HV_CHECK_BANG_PATH`, 11033) pero el arranque no.
- Impacto: herramientas y wrapper de CTRL+C no se encuentran y la evidencia se escribe en una ruta que nadie espera; el diario sigue mostrando una ruta "valida".
- Recomendacion: al inicio, `setlocal DisableDelayedExpansion` para capturar `%~dp0` y comparar con la version expandida, abortando con mensaje claro si difieren.
- Limite: `%` en la ruta no se pudo probar (cmd /c lo expande antes de llegar al .bat; es una limitacion del invocador, no del script).

### S-04 MEDIO - Hash de los originales solo en los flujos de "clon completo"; los de un solo disco no prueban que el origen quedo intacto
- Hay PRE+POST de originales en: VirtualBox clon completo (6847/6895), VMware clon completo (8591/8682), Hyper-V clon completo (12865/13034). VMware reconstruccion de snapshot solo PRE (8340, sin POST). Flujos de un solo disco (VMware 7373, VirtualBox 6203, Hyper-V 11537, QEMU 14793) hashean solo la salida. QEMU hashea el archivo origen antes (14690) pero no despues, y para un .vmdk con extents solo hashea el descriptor (esto si esta declarado en el informe).
- `VMWARE_ORIGINALS_INTEGRITY` (10224) esta bien disenada: hashea si la sonda de quiescencia da limpio, y si no emite referencia "no reproducible" en vez de un hash sin valor. Pero solo se llama desde 8340 y 8591.
- Ademas `VBoxManage` (`list hdds`, `showvminfo`, `clonevm`) arranca VBoxSVC, que puede reescribir `VirtualBox.xml`/`.vbox` del equipo (lo reconoce `Listar-DiscosVM.ps1` en su cabecera; `VBOX_CLOSEMEDIUM` 3557 lo declara para el registro de medios). En los flujos de un solo disco no se hashea `.vbox`/`VirtualBox.xml` antes/despues.
- Recomendacion: POST de originales tambien en VMware reconstruccion y en los de un solo disco (al menos metadatos tamano+mtime+hash de descriptor/.vbox/.vmx).

### S-05 MEDIO - Salidas parciales que conservan el nombre de una imagen completa
- QEMU: ante fallo (`:14760-14769`) o abortado (`:14752-14759`) el log dice "NO se declara artefacto derivado utilizable" pero el `.raw/.img` parcial se queda con su nombre. En el flujo de re-ejecucion pide confirmar sobrescritura, pero un tercero que reciba la carpeta ve un `.raw` de tamano parcial sin marca.
- VMware en caliente (`:9343-9347`) igual con `VMW_HOT_IMG`.
- `hv_savedstate_to_raw.ps1:332` abre con `FileMode.Create`; ante error de lectura/truncado (`:349-364`) sale con codigo 1 pero deja el `.raw` a medias (el comentario justifica no rellenar con ceros, correcto, pero no renombra ni borra). El `.bat` lo trata como fallo (`HVCV_GENERIC`).
- Consolidacion Hyper-V: `Remove-Item $workDir` (12576) solo se ejecuta tras MERGE_OK; con MERGE_FAIL queda `Consolidation\Working\` con copias completas de los discos.
- Recomendacion: escribir a `<nombre>.PARCIAL` y renombrar solo con codigo 0 + tamano esperado; o renombrar a `.INCOMPLETO` en el camino de error; limpiar `Working` en `finally`.

### S-06 MEDIO - Sin comprobacion de espacio libre en los modulos de VM
- La unica comprobacion con veredicto esta en la adquisicion de disco fisico (`:1776`). En VM: VirtualBox muestra el espacio del area de trabajo (3461-3480, informativa), el resto no. qemu-img con `-S 0` asigna el tamano virtual completo (T-15: discos de 64 MiB virtuales dieron `.raw` de 67 108 864 bytes), asi que un VMDK/VHDX dinamico de 40 GB reales y 500 GB virtuales exige 500 GB.
- Impacto: fallo tardio por disco lleno (con salida parcial, ver S-05). La herramienta si devuelve codigo de error ante `No space left` (no se pudo forzar aqui), y el script lo trata como fallo.
- Recomendacion: leer `virtual size` de `qemu-img info` y compararlo con el libre del destino antes de convertir (mismo patron que 1776-1807).

### S-07 BAJO - `SANITIZE_SEG` deja pasar `..` y no neutraliza `& < > | ' %`; hay dos saneadores distintos
- `AMBARDFIR.bat:15759-15779` (caso/evidencia) frente a `:4297` (`SANITIZE_NAME`, si quita `& < > | * ? \ / :` y espacio).
- Evidencia (T-07): Caso `..` produjo `Caso: .. ` y `Adquisiciones: ...\smoke\Evidencias\..\SIN_ID` (la carpeta se creo en `smoke\SIN_ID`, fuera de `Evidencias`). Caso `1&echo PWN>x` llego al mkdir; el mkdir lo rechazo por el `>` y el script cayo a la raiz de evidencias con aviso (T-05), sin ejecutar nada.
- Impacto: la evidencia puede quedar fuera de la raiz (solo por entrada del propio operador). No hubo inyeccion de comandos: los valores se tratan con `!var!` o entre comillas.
- Recomendacion: `if "!_s!"==".." / "."` y reutilizar `SANITIZE_NAME` tambien en el repositorio por caso.

### S-08 BAJO - El diario altera los datos de identificacion del caso declarados por el operador
- `AMBARDFIR.bat:15410` (`call :LOG_EVENT "... !FORENSIC_CASE! ..."`): la segunda pasada de `call` expande `%VAR%`, elimina `^` y las comillas.
- Evidencia (T-06): entrada `%USERNAME%^&x"y!z!` quedo registrada como `<usuario>^&xy`. Ademas se pierde el `!z!`.
- Impacto: el registro de cadena de custodia no refleja literalmente lo que escribio el operador (solo ocurre con `%`, `^`, `"`, `!`).
- Recomendacion: pasar el mensaje por variable (`_le_msg`) en vez de por argumento de `call`, como ya se hace en `ACQ_CMD`.

### S-09 MEDIO - `hv_savedstate_to_raw.ps1` escribe `.raw.info.txt` y `.raw.sha256` en ASCII: se pierden enie y tildes
- Archivo: `Sistema\lib\hv_savedstate_to_raw.ps1:437` y `:478` (`Set-Content -Encoding ASCII`).
- Evidencia (T-12): `Origen: C:\Casos\Año_Ñandú\vm.vmrs` quedo `C:\Casos\A?o_?and?\vm.vmrs`.
- Impacto: ruta de origen y nombre de archivo en la ficha y en el `.sha256` no coinciden con los reales; `sha256sum -c`/herramientas de verificacion fallaran en nombres con enie. Es el idioma de uso previsto.
- Recomendacion: `-Encoding UTF8` (o escribir con `[IO.File]::WriteAllText(..., UTF8Encoding($false))`).

### S-10 BAJO - El modulo QEMU acepta como destino la misma carpeta del origen
- `AMBARDFIR.bat:14485-14487` (`VALIDATE_DEST_DIR` solo valida ruta absoluta y que la unidad exista) y `:14747,14792,14796`. Si el operador elige la carpeta del VMDK original se escriben ahi `.raw`, `qemu-img_stderr.log`, `destino_hashes.txt`, `conversion_report.txt`.
- El destino por defecto es `Derivados\` (correcto). No hay aviso de "mismo directorio/volumen que el origen".
- Recomendacion: rechazar o advertir si `dir(destino) == dir(origen)` o misma unidad que un origen fisico.

### S-11 BAJO - QEMU: se declara "origen estatico" pero se usa `-U` sin sondear si esta en uso
- `AMBARDFIR.bat:14659-14663, 14742-14744, 14831`. El comentario reconoce que sin `-U` falla con "Failed to get shared 'write' lock", es decir, con el origen en uso. El informe de conversion no lleva la advertencia de consistencia ante fallos (crash-consistent) ni "ventana de smear" que si lleva la via en caliente de VMware (9267-9320, correcta y bien documentada).
- Recomendacion: reusar `VMWARE_PROBE_QUIESCENT` (o una sonda equivalente) y escribir en el informe "origen en uso: imagen no estatica" cuando falle.

### S-12 MEDIO - Terceros: 56 de 241 binarios sin firma, firma de qemu-img no validable, sin licencias de redistribucion, sin manifiesto de integridad contrastado
- T-14 (Get-AuthenticodeSignature, solo lectura): 184 Valid, 56 NotSigned, 1 UnknownError.
- NotSigned relevantes: `dc3dd.exe`, `dd.exe`, `ewfacquire/ewfexport/ewfinfo/ewfverify.exe`, `ftkimager.exe` (v. sin metadatos) y sus DLL, `HashMyFiles.exe` (x64 y x32; es el UNICO motor de hash admitido), `7zr.exe`, `vm2dmp.exe`, DLL de QEMU/Cygwin/libewf.
- `qemu-img.exe` (9.2.0): `UnknownError`, "Un certificado requerido no se encuentra dentro del periodo de validez..." (firmante Universitat Mannheim, certificado vencido el 2023-12-09, con sello de tiempo Sectigo). No es evidencia de manipulacion, pero no se puede dar por "Valid" sin revalidar.
- Firmados validos: KAPE y modulos EZ Tools (Eric R. Zimmerman), `kape.exe` 1.3.0.2, VBoxManage/VBoxSVC (Oracle, 7.2.8r173730), vmrun/vmware-vdiskmanager/vixDiskCheck (Broadcom, 25.0.0), DumpIt/Comae (Magnet Forensics, 3.1.0.0), winpmem (Velocidex), adb (Google), Windows Terminal (Microsoft), `vmsavedstatedumpprovider.dll` (Microsoft), `vstor2-x64.sys` (Microsoft WHCP).
- Licencias: hay archivos de licencia para dd, libewf, DumpIt (LICENSE.txt), adb y Terminal. NO hay licencia/EULA incluida para KAPE (Kroll, su licencia limita la redistribucion y exige descarga desde el proveedor), FTK Imager (Exterro/AccessData, EULA propietaria, no redistribuible), VMware VDDK/vmrun (Broadcom), VirtualBox (GPLv3 + exige oferta de codigo fuente si se redistribuye) ni QEMU (GPLv2). No he comprobado los terminos vigentes de cada proveedor: es un riesgo legal a validar, no un hallazgo tecnico.
- El inventario de herramientas con SHA-256 (`Herramientas_SHA256.txt`, `TOOL_INVENTORY_ONCE`) se registra pero NO se compara con una linea base conocida: un binario sustituido se registraria sin alarma.
- Recomendacion: publicar un manifiesto firmado de hashes del toolkit y verificarlo al arrancar; documentar procedencia/version/licencia por herramienta; sustituir o reverificar `HashMyFiles` (sin firma y es la raiz de confianza del hash).

### S-13 INFORMATIVO (positivo) - Driver `vstor2` incluido pero NO instalado por el script
- `Virtualizacion\VMware\vdiskmanager\bin\vstor2install.bat` y `AMD64\vstor2-x64.sys` (firmado por Microsoft WHCP) existen en el arbol. Grep en `AMBARDFIR.bat` y `Sistema\lib\*.ps1`: ninguna referencia a `vstor2install`/`sc create`; el script no instala drivers. Aun asi, la presencia de un `.sys` y su `.bat` de instalacion en la herramienta debe documentarse en el plan de seguridad (y se podria eliminar, no se usa).

### S-14 BAJO - Resolucion de binarios, directorio actual y temporales fijos
- Se antepone System32 al PATH (`:17`), bien. Pero `cmd.exe` busca primero en el directorio actual; el wrapper arranca con `CreateProcess("cmd.exe /s /c ...")` (`forensic_wrapper.ps1:338`), sin ruta absoluta; el `.bat` no hace `cd` al toolkit. Si se lanza con CWD en un medio no confiable con `cmd.exe`/`powershell.exe`/`reg.exe` plantado, ganaria. Mitigacion: `cd /d "%~dp0"` o rutas absolutas bajo `%SystemRoot%\System32`.
- Fallback a PATH para `vmrun.exe`/`vmware-vdiskmanager.exe` (5556, 5562) y para `vmsavedstatedumpprovider.dll` (hv_savedstate_to_raw.ps1:212-223), tras toolkit/Program Files/SDK. Se registra la ruta resuelta en el diario (5563-5566), lo que es una buena practica.
- Temporales: casi todo usa GUID (NEWGUID). Excepcion: `%TEMP%\kape_menu.ps1` y `%TEMP%\kape_target.txt` (4551-4598), nombres fijos, ejecutado con `-ExecutionPolicy Bypass`; el contenido de `kape_target.txt` pasa a `TARGET`. Un proceso del mismo usuario podria plantarlos (carrera). Riesgo bajo (mismo usuario) pero trivial de corregir con GUID.
- `-ExecutionPolicy Bypass` se usa en todas las invocaciones de .ps1 propios (91, 248, 4588, 4924, 4988, 5132, 7714, 11447, 11956, 12240, 12597, 12967, 13405, 14900). Los .ps1 son del toolkit (se supone integros); no hay Bypass sobre contenido externo. Informativo.

### S-15 INFORMATIVO - MENU_WRITEBLOCK: no toca el registro; el atributo persiste y no se revierte al salir
- `AMBARDFIR.bat:585-791`: usa `Set-Disk -Number N -IsReadOnly $true/$false` (690, 741), con confirmacion [S/N], relectura del estado (`WB_READ_STATE`, 781) y asiento de diario en cada rama. NO modifica `StorageDevicePolicies\WriteProtect` ni ninguna otra clave: no hay `reg add` ni `Set-ItemProperty` en todo el .bat (grep). La premisa "cambia politica de registro del sistema" no se cumple.
- Pendientes: (a) el estado IsReadOnly del disco persiste tras salir del script y tras reinicio; no hay rastreo de discos bloqueados ni recordatorio al salir (se registra en el diario cada bloqueo/desbloqueo). (b) El listado de discos (617) no marca disco de sistema/arranque; el numero solo se valida como digitos (630). (c) El bloqueo solo cubre la pila de almacenamiento de Windows (esta declarado en pantalla y en el diario, correcto). No se ejecuto ninguna opcion de bloqueo (prohibido); estado: no verificable aqui.

### S-16 INFORMATIVO - Interrupciones: el aislamiento de CTRL+C evita la mayoria de los estados a medias
- `launch_noctrlc.ps1` hace que el `cmd.exe` del framework y sus hijos directos ignoren CTRL+C (hereda `SetConsoleCtrlHandler(NULL,TRUE)`); el wrapper de adquisicion lo gestiona con confirmacion. Esto convierte en poco probables los casos "CTRL+C a mitad de `vmrun snapshot`" (el aviso de 9042 "NO pulse CTRL+C" solo aplica al modo degradado). Lo que SI interrumpe es cerrar la ventana o matar el proceso. Entonces: snapshot `FORENSE_<UTC>` creado en la VM de origen se queda por diseno (9084 avisa de no borrarlo); una VM suspendida por `vmrun suspend` (7637) queda suspendida si el operador cierra antes de la pregunta de reanudar (7927); VirtualBox deja un clon `ForensicTemp_<GUID>` registrado y su carpeta en `%TEMP%\vbox_snap_work_*` (se avisa en 3712-3725 si falla la limpieza, no si se cierra la ventana). No hay politica WriteProtect (S-15). Estos estados quedan registrados al principio de cada accion en el diario, no hay rutina de "recuperacion tras cierre".

### S-17 INFORMATIVO - El inventario de herramientas sobredeclara cmdlets Hyper-V
- `AMBARDFIR.bat:16155` lista `Checkpoint-VM, Remove-VMSnapshot, Set-VM`. En el .bat solo aparecen en comentarios (p. ej. 11769, "ya no se alteran"); los cmdlets realmente invocados que alteran la VM son `Stop-VM` (10847, tras confirmacion, sin `-Force`), `Save-VM` (11916, tras advertencia/confirmacion) y `Start-VM` (12162, tras confirmacion), y en copias de trabajo `Set-VHD -ParentPath` y `Merge-VHD -Force` (12509, 12545).
- Recomendacion: ajustar el texto para que el informe no afirme operaciones que no se hacen.

### S-18 INFORMATIVO - `Listar-DiscosVM.ps1`: limites del barrido de huerfanos
- Un `.vdi` huerfano en la raiz de `defaultMachineFolder` (no dentro de una carpeta de VM registrada) no se listo (T-04); el barrido de huerfanos de VirtualBox se hace por carpeta de VM (683) mas el MediaRegistry global (689). En VMware, los descriptores sinteticos aparecen con 0 MB porque los extents no existen (esperado). El script es de solo lectura (sin `Out-File`/`Set-Content`/`Remove-*`/`New-Item`; sin invocaciones a VBoxManage/vmrun), confirmado por lectura y por T-03.

### S-19 INFORMATIVO - Higiene del paquete
- El proyecto incluye `ProyectoFinal\Logs\` con diarios reales (host `<HOST>`, usuario, rutas `C:\Users\<usuario>\...`, fechas de agosto de 2026). Excluir antes de entregar/difundir.

---------------------------------------------------------------------------
## 2. Operaciones que escriben o alteran la VM o sus archivos (revision de la zona virtualizacion)

| Plataforma | Comando | Lineas | Que altera | Confirmacion | Registro | Sobre copia |
|---|---|---|---|---|---|---|
| VMware | `vmrun suspend` | 7637 | escribe .vmss/.vmem en la carpeta origen | si, `[S/N]` (7627); no se ejecuta si ya esta apagada/suspendida (7585-7613) | `LOG_CMD` + `LOG_EVENT` "ESCRITURA SOBRE EL ORIGEN" | no (inherente) |
| VMware | `vmrun start` (reanudar) | 7935 | destruye .vmss, el invitado vuelve a escribir | si, con aviso explicito (7917-7928) | si | no |
| VMware | `vmrun stop ... soft` | 8765, 8972 | apagado ACPI normal | si (8744-8749) | si | no |
| VMware | `vmrun snapshot` | 9049, 9762 | crea snapshot en el origen y congela la base | opcion elegida del menu, con aviso de minutos/no borrar | `LOG_CMD` | no (queda en el origen) |
| VMware | `vmware-vdiskmanager -r ... -t 0` | 7349, 8368 | crea disco nuevo; origen solo lectura | n/a | si | escribe a destino |
| VMware | `-d`, `-k` (compactar/desfragmentar en sitio) | no aparece | n/a | n/a | n/a | n/a |
| QEMU | `qemu-img convert/info -U` | 9322, 14664, 14748 | solo lectura del origen | n/a | si | destino aparte |
| QEMU | `commit`, `rebase`, `amend`, `resize` | no aparece | n/a | n/a | n/a | n/a |
| VirtualBox | `clonevm --snapshot ... --register` | 3650 | alta de VM temporal en `VirtualBox.xml` del host | no (parte del flujo "snapshot") | si | trabaja sobre un clon temporal |
| VirtualBox | `clonemedium` + `closemedium` (destino) | 3690, 3561 | registra y da de baja la copia; no usa `--delete` | no | `LOG_CMD`, aviso si falla | n/a |
| VirtualBox | `unregistervm --delete` | 3709 | solo sobre `ForensicTemp_<GUID>` creada por el script | no | si, avisa de restos | solo el clon temporal |
| VirtualBox | `controlvm`, `startvm`, `discardstate`, `snapshot take/delete` | no aparece (solo en comentarios) | n/a | n/a | n/a | n/a |
| VirtualBox | `debugvm dumpvmcore` | 6445 | lectura de memoria | n/a | si | destino aparte |
| Hyper-V | `Stop-VM` (sin -Force) | 10847 | apagado normal | si (10800) | si | no |
| Hyper-V | `Save-VM` / `Start-VM` | 11916 / 12162 | detiene y luego reanuda la VM | si, con "DETENDRA la ejecucion" (11859) | si | no |
| Hyper-V | `Export-VM` | 12883 | solo lectura de la VM; escribe en destino | n/a | si | destino aparte |
| Hyper-V | `Set-VHD -ParentPath -IgnoreIdMismatch`, `Merge-VHD -Force` | 12509, 12545 | escribe en COPIAS en `Consolidation\Working` | n/a | salida a archivo | si, sobre copias; los discos de `Disks\` no se tocan (12488) |
| Todas | `del`/`rmdir` | 3658, 3711, 9216, 13851, 14336, 14652 | solo temporales, destino propio, o arbol extraido con confirmacion y contenedor verificado (13839-13850) | si en los de evidencia | si | n/a |

Barrido global: no hay `format`, `diskpart`, `clean`, `mountvol`, `takeown`, `icacls`, `vssadmin`, `bcdedit` (solo `bcdedit /enum` de lectura, 15368), `reg add/delete`, `sc`, `net stop`, `taskkill`, `Set-ExecutionPolicy`, `robocopy /MIR /PURGE /MOVE`. Los `move /Y` (1006, 1013, 3105, 14982) son sobre temporales/destino propio.

Conversion de contenedor frente a adquisicion bit a bit. Lo que se produce es la conversion logica del disco virtual al contenido del disco invitado (raw 1:1 del espacio virtual), NO una adquisicion bit a bit del medio fisico que lo contiene: hay metadatos (descriptor, sectores vacios del contenedor dinamico, espacio libre del anfitrion) que no estan. El informe de conversion VMware en caliente y el de QEMU lo declaran en parte (descriptor vs datos, `-S 0` no cambia bytes). Para discos dinamicos, la salida `-S 0` es tamano virtual completo (T-15); el hash del raw es del contenido, no comparable con el hash del contenedor. `-U` (force-share) esta documentado en la via en caliente de VMware como "ventana de smear", crash-consistency y `--salvage` con ceros declarados (9267-9320, 9365-9380): correcto. En la via QEMU esta menos claro (S-11).

---------------------------------------------------------------------------
## 3. Registro de pruebas

Todas las rutas relativas a `...\scratchpad\qa\`. Ninguna prueba toco el proyecto.

### T-01 Analisis sintactico de los tres .ps1
- Objetivo: detectar errores de sintaxis.
- Preparacion: ninguna.
- Procedimiento: `[System.Management.Automation.Language.Parser]::ParseFile` sobre `Listar-DiscosVM.ps1`, `hv_savedstate_to_raw.ps1`, `forensic_wrapper.ps1` (los dos primeros pedidos; el tercero extra).
- Esperado: 0 errores.
- Obtenido: `errores=0` en los tres.
- Estado: APROBADO.

### T-02 Funcional de Listar-DiscosVM.ps1 con datos sinteticos
- Objetivo: clasificar discos/VMs de VirtualBox y VMware sin tocar el perfil real.
- Preparacion: `fake\prof\` con `.VirtualBox\VirtualBox.xml` (carpeta `VM Ñandú (1)` con `&` en el nombre de VM, `MachineEntry`, MediaRegistry global con medio ausente), `.vbox` con `base.vdi` + diferencial `Snapshots\{diff-1}.vdi` (anidado), `huerfano.vdi` en la raiz de `vms`, `AppData\Roaming\VMware\inventory.vmls` con un `.vmx` real y otro inexistente, `.vmx` con `scsi0:0/0:1.fileName`, dos descriptores VMDK (parentCID ffffffff y diferencial con `parentFileNameHint`). El script no tiene parametros de ruta (solo `-Max`) pero toma `VBOX_USER_HOME`, `USERPROFILE` y `APPDATA` del entorno: se redirigieron en el proceso de prueba. Leido el codigo: no hay escrituras (solo stdout), por lo que es seguro.
- Procedimiento: `powershell -NoProfile -File Listar-DiscosVM.ps1` con esas variables.
- Esperado: base y diferencial identificados; VMware con cadena base/diferencial; medio ausente marcado; nota de VM inexistente; Hyper-V no consultado sin admin; nombre con `Ñ`, `&` y tilde intactos.
- Obtenido (extracto literal): `#VM|VM Ñandú & test|REGISTRADA en VirtualBox.xml`; `#D|1|BASE|vdi|2|raiz de la cadena de diferenciales|...\VM Ñandú (1)\base.vdi`; `#D|2|SNAPSHOT ACTIVO|vdi|1|la VM esta corriendo sobre este diferencial|...\Snapshots\{diff-1}.vdi`; `#D|3|AUSENTE (REGISTRADO SIN VM)|vdi|0|...(la ruta declarada no existe)|...\gone\Missing.vdi`; VMware: `#D|4|BASE|vmdk|0|conectado a la maquina ahora mismo`, `#D|5|SNAPSHOT ACTIVO|vmdk|0|...`; `#NOTA|Hyper-V NO consultado: se requiere Administrador...`; `#NOTA|VMware: se referencia ...\nonexist\x.vmx ... ya NO existe`.
- Estado: APROBADO. Observacion (S-18): `huerfano.vdi` en la raiz de `defaultMachineFolder` no se listo.

### T-03 Integridad de las entradas del T-02
- Procedimiento: SHA-256 de los 10 archivos de `fake\` antes y despues (`hash_before.txt`).
- Esperado/obtenido: identicos; 10 archivos antes y despues.
- Estado: APROBADO.

### T-04 Smoke test sin elevacion y sin interfaz
- Preparacion: copia de `AMBARDFIR.bat` y `Sistema\lib` a `smoke\Windows\`, `Sistema\herramientas` vacia. Entorno `FORENSIC_READY=1`, `FORENSIC_LANG=ES`.
- Procedimiento: `cmd /c AMBARDFIR.bat /ELEVADO` con stdin redirigido (una linea vacia) y tiempo maximo 120 s (.NET `Process`).
- Esperado: degradacion sin UAC y cierre tras 25 lecturas vacias.
- Obtenido: exit 0 en 20,7 s; 603 lineas de salida. "ADVERTENCIA: Ejecutando sin privilegios de Administrador", "Ya se pidio elevacion una vez ... no se insiste", `[WARN] Motor de hash (HashMyFiles) No operativo: la evidencia quedaria SIN hash`, KAPE/QEMU "No disponible", Hyper-V "No habilitado", VMware/VirtualBox "No detectado", menu, y `Sin respuesta tras 25 intentos: la entrada estandar parece estar agotada o redirigida. Se cierra en lugar de seguir girando.` No se abrio UAC ni ventanas. Se crearon `smoke\Evidencias\SIN_CASO\{Logs,SIN_ID}`, `Caso.txt` y diarios dentro de `smoke\`.
- Estado: APROBADO.

### T-05 Entradas maliciosas canalizadas sin pausas (primer intento)
- Procedimiento: 12 lineas de golpe (`1&echo PWN_CASO>pwn_caso.txt`, `"&echo PWN_EVID>...`, `!x!&echo PWN_EX>...`, vacio, `1&echo PWN_MENU>...`, `"`, `!x!`, `%PATH%`, `^&|<>`, `8`, vacio, `0`), CWD `wd2`.
- Obtenido: ningun archivo `pwn*`. La carpeta del caso `1&echo_PWN_CASO>pwn_caso\SIN_ID` no se pudo crear y salio el aviso "No se pudo crear la carpeta del caso ... Se usara la raiz de evidencias". Los procesos hijos consumieron parte del stdin (los campos siguientes quedaron por defecto), de modo que ese intento NO alcanzo el menu con mis lineas.
- Estado: APROBADO para inyeccion; la parte "menu" se rehizo en T-06.

### T-06 Entradas maliciosas con pausas entre lineas
- Procedimiento: igual pero escribiendo una linea cada 2-8 s: Caso `Caso&echo PWN_CASO>pwn_c.txt`, otras dos del identificador, `%USERNAME%^&x"y!z!`, vacio, `1&echo PWN_MENU>pwn_m.txt`, `"`, `!x!`, `^&|<>`, `8`, vacio, `0`; CWD `wd4`.
- Esperado: sin ejecucion de comandos; opcion 8 funciona.
- Obtenido: exit 0; ningun `pwn*` en `qa\`; "Opcion invalida" para las entradas basura; la opcion 8 mostro "REGISTRO DE COMANDOS EJECUTADOS ... Aun no hay comandos registrados en esta sesion". Diario: `SESION INICIADA. Caso: Caso&echo PWN_CASO>pwn_c.txt / Evidencia: <usuario>^&xy` (la alineacion exacta de las entradas con cada campo fue desplazada una posicion por los procesos hijos; no puedo afirmar que linea llego a que prompt, pero si que las cadenas con `& > " ! ^ %` llegaron al programa y no se ejecuto nada).
- Estado: APROBADO. Observacion S-08 y S-09 (`%USERNAME%` expandido, `"`/`!z!` perdidos en el diario).

### T-07 Caso con `..`
- Procedimiento: caso `..` (primer prompt), resto por defecto.
- Obtenido: diario `Caso: .. / Evidencia: SIN_ID`, `Adquisiciones: ...\smoke\Evidencias\..\SIN_ID`; se creo `smoke\SIN_ID` fuera de `Evidencias`.
- Estado: FALLIDO (S-07).

### T-08 Rutas especiales de instalacion
- Procedimiento: copia del toolkit minimo en `esp\<nombre>\Windows\` y arranque con stdin vacio para: `Año (x86) & Ñandú`; `O'Brien (2) ^caret`; `Dir con !bang! y exclamacion`.
- Obtenido: los dos primeros: exit 0, 603 lineas, `Evidencias\SIN_CASO\{Logs,SIN_ID}` junto al toolkit, cierre ordenado a las 25 lecturas. El tercero: exit 0, pero `Modulo de control CTRL+C: No encontrado` (3 advertencias en lugar de 2) y se creo `esp\Dir con  y exclamacion\Evidencias` (sin `!bang!`), no `esp\Dir con !bang! y exclamacion\Evidencias`.
- Estado: APROBADO (apostrofo, `&`, parentesis, `^`, tilde, enie) / FALLIDO (`!`) - S-03. `%` no probable (ver S-03).

### T-09 Nombre de VM con `"` y `'` (replica)
- Procedimiento: .cmd propio que reproduce el patron del .bat (`!_x:'=''!` y `powershell -Command "... '!_x_ps!' ..."`) con nombres `a" ; Write-Output PWN_INJECTED ; "b` y `a' ; Write-Output PWN2 ; 'b" ; Write-Output PWN3 ; "c`.
- Obtenido: `NAME=a ; Write-Output PWN_INJECTED ; b` y `NAME=a' ; Write-Output PWN2 ; 'b ; Write-Output PWN3 ; c`: sin inyeccion (el texto queda como cadena), pero el nombre sale alterado (se pierde `"`), por lo que `Get-VM -Name` no lo encontraria: fallo seguro, sin consecuencias de seguridad. Un nombre con `'` se duplica correctamente.
- Estado: APROBADO (para nombres de VM; el escapado de `'` de 11226/12808/10740 funciona).

### T-10 Replica de la sonda de quiescencia (S-01)
- Procedimiento: ver S-01 (`inj2\probe.cmd`, `inj2\vm\`).
- Obtenido: ver S-01. Se creo `inj2\run\marker_inyeccion.txt` con contenido `PWN`.
- Estado: FALLIDO (hallazgo S-01).

### T-11 Analisis de literal con apostrofo (S-02)
- Obtenido: error de analisis `Falta la cadena en el terminador: '.` para `'C:\Casos\O'Brien\HyperV\Disks'`; 0 errores para la cadena con inyeccion.
- Estado: FALLIDO (S-02).

### T-12 Codificacion de `hv_savedstate_to_raw.ps1` (S-09)
- Procedimiento: `Set-Content -Encoding ASCII` con `Origen: C:\Casos\Año_Ñandú\vm.vmrs`, lectura posterior.
- Obtenido: `C:\Casos\A?o_?and?\vm.vmrs`.
- Estado: FALLIDO (S-09). Es una replica de la llamada (no se pudo ejecutar la conversion real: necesita `vmsavedstatedumpprovider.dll` + un `.vmrs`).

### T-13 Conversion qemu-img con los flags del .bat sobre discos sinteticos
- Preparacion: `qemu-img create` de `disco Ñ (1).vmdk` (monolithicSparse), `d.vhdx`, `d.vdi` de 64 MiB.
- Procedimiento: `qemu-img convert -p -f <fmt> -O raw -U -S 0 -t writeback` (mismo comando de 14748) y hash SHA-256 de los origenes antes/despues; casos de error: origen inexistente, `-f` erroneo, destino inexistente.
- Obtenido: los tres `rc=0` con `.raw` de 67 108 864 bytes; origenes identicos antes/despues; origen inexistente `rc=1` ("Could not open ... El sistema no puede encontrar el archivo"); formato erroneo `rc=1` y no crea salida; destino inexistente `rc=1` ("Could not create ... No such file or directory").
- Estado: APROBADO. No se pudo provocar "disco lleno" ni `Ctrl+C` a mitad.

### T-14 Firmas Authenticode (solo lectura)
- `Get-AuthenticodeSignature` sobre 241 EXE/DLL/SYS (excluye volatility3). Resultado en `firmas.csv`. Resumen: Valid 184, NotSigned 56, UnknownError 1 (`qemu-img.exe`, certificado vencido). Ver S-12.
- Estado: INFORMATIVO.

### T-15 Efectos fuera de `qa\`
- Procedimiento: comparacion del contenido de `%TEMP%` antes/despues, busqueda de archivos modificados en el proyecto en los ultimos 40 min, `StorageDevicePolicies\WriteProtect`, `.VirtualBox` real.
- Obtenido: proyecto sin cambios recientes (ultimas escrituras: agosto; `Logs\` no cambio); `%TEMP%` solo nuevos `__PSScriptPolicyTest_*.ps1/.psm1` (los crea PowerShell, no el .bat); `WriteProtect` no existe (como antes); sin `VBoxSVC.log` en el perfil real. Se ejecutaron `VBoxManage --version` y `qemu-img --version` del toolkit (solo lectura).
- Estado: APROBADO.

### T-16 No ejecutadas (BLOQUEADAS)
- Opciones 1, 3, 7 del menu y todo flujo de adquisicion: prohibidas por el encargo o sin hardware.
- VirtualBox/VMware/Hyper-V reales (clonevm, vmrun, Export-VM, consolidacion, Save-VM, Merge-VHD): sin hipervisor en el equipo. Estado: BLOQUEADO.
- Escenarios de disco lleno, destino desconectado a mitad, cierre de ventana en medio de una adquisicion: no se simularon. Se razono por lectura (S-05, S-06, S-16).
- Comprobacion de administrador: la prueba sin elevacion si se hizo (T-04); la rama con admin no se ejecuto.

---------------------------------------------------------------------------
## 4. Estado de las funcionalidades de virtualizacion

| Funcionalidad | Estado | Base |
|---|---|---|
| Inventario y clasificacion de discos VM (`Listar-DiscosVM.ps1`) | Correcta (VirtualBox/VMware con datos sinteticos); Hyper-V no verificable | T-01..T-03 |
| MENU_VM, deteccion de hipervisores | Correcta en degradacion (todo "no detectado") | T-04 |
| VirtualBox: adquisicion de disco, snapshot via clon temporal, clon completo con PRE/POST de originales, memoria `.sav`/`dumpvmcore` | No verificable (sin VirtualBox); por lectura, bien disenada, sin alteracion de la VM | lectura |
| VMware: disco con vdiskmanager `-r`, reconstruccion de snapshot, clon completo, memoria con suspend, en caliente con `qemu-img -U` | No verificable; por lectura, correcta salvo S-01 (sonda) y S-04 (POST) | lectura, T-10 |
| Hyper-V: discos, memoria `Save-VM`, `Export-VM`, consolidacion en copia | No verificable; por lectura, correcta salvo S-02/S-05 | lectura |
| Conversion de `hv_savedstate_to_raw.ps1` | Parcial: sintaxis OK, escritura de metadatos en ASCII (S-09), sin limpieza en fallo (S-05) | T-01, T-12 |
| Modulo QEMU (conversion a raw) | Correcta funcionalmente (T-13); parcial en controles (S-05, S-06, S-10, S-11) | T-13 |
| Hash de originales PRE/POST | Parcial: completo en clones; ausente en flujos de un solo disco (S-04) | lectura |

---------------------------------------------------------------------------
## 5. Lo que esta bien hecho

- No se ejecuta `vmware-vdiskmanager -d/-k`, ni `qemu-img commit/rebase/amend/resize`, ni `VBoxManage controlvm/snapshot/startvm/discardstate`. Las alteraciones del origen (suspend, stop soft, snapshot, Save-VM) piden confirmacion o son una opcion explicita, se comprueban antes (la VM ya suspendida/apagada no se toca) y se registran con `LOG_CMD`/`LOG_EVENT` como escritura sobre el origen.
- VirtualBox opera siempre sobre una VM clonada temporal con GUID, desregistrada con `--delete` solo sobre ese nombre; `closemedium` sin `--delete`; avisa si queda algo.
- Consolidacion Hyper-V sobre copias en `Working`, con verificacion de postcondiciones (hoja desaparece, raiz sin padre).
- Hash de originales: la sonda de quiescencia y la "referencia no reproducible" evitan presentar como integridad un hash de una fuente viva; PRE/POST/copia en los clones completos.
- Documentacion honesta de limitaciones: `-U` y `--salvage` (ventana de smear, ceros declarados), mitigacion de WB "NO equivale a un write blocker fisico" (en pantalla y en el diario), supuestos del `.raw` de Hyper-V (rango contiguo, sin analizabilidad verificada).
- Validacion de destino (`VALIDATE_DEST_DIR`), `ENSURE_DIR`, aviso de MAX_PATH, rechazo de `!` en destinos Hyper-V, escapado `'` de los nombres de VM, `set /p` en lugar de `for /f` para comandos con `!`, temporales con GUID, `ACQ_CMD` por archivo con centinela.
- `launch_noctrlc.ps1` + wrapper con confirmacion; cierre ordenado ante stdin agotado; degradacion sin PowerShell, sin robocopy, sin hash, sin admin.
- Ninguna instalacion de driver, ni registro, ni servicios, ni cambios de politica de ejecucion; System32 antepuesto al PATH; rutas de herramientas registradas.
- `Listar-DiscosVM.ps1` estrictamente de solo lectura y sin invocar VBoxManage/vmrun; abre VMDK con `FileShare.ReadWrite`; distingue AUSENTE/HUERFANO/CADENA ROTA y lo dice en lugar de omitirlo.

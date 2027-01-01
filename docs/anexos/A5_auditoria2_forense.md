> **Qué es esto:** el informe de la segunda auditoría, en la parte forense. Revisó los arreglos de una versión intermedia de la v3.1.
>
> **Quién lo escribió:** Claude, de Anthropic, el 15/11/2026, con Claude Code y dentro del propio proyecto. No es una auditoría independiente.
>
> **Términos del texto:** «agente 1» y «agente 3» son A1 y A3, y la auditoría que llama «mía» es A2. «El director» es la sesión principal de Claude Code, que le dio las instrucciones, y «el autor», Euclides Junior Ángeles Alcántara. Los apartados 4, 6 y 7 son textos propuestos y avisos para preparar la defensa: no describen la versión actual.
>
> Se conserva como se escribió, porque es el registro original de la revisión y los códigos de hallazgo del repositorio remiten a él. Los números de línea son los del código de aquel momento, así que no coinciden con la versión actual. Las rutas, el nombre del equipo y los usuarios están anonimizados. Lo que se arregló de aquí está resumido en [INFORME_AUDITORIA.md](../INFORME_AUDITORIA.md).

# Segunda auditoria forense (DFIR) - AMBARDFIR v3.1

Alcance: solo lectura sobre el proyecto. Revise el diff (cambios_v31.diff.txt), el AMBARDFIR.bat corregido (todas las marcas "[v3.1 - AUD", 31), Sistema\lib\journal_seal.ps1, Verificar-Sellos.bat, docs\USO.md y docs\REFERENCIAS.md, los sandbox de pruebas_final (Forensic_Seals.jsonl, diarios), Pruebas\Test-Funcional.ps1 y los cuatro textos de diapositivas.
Pruebas propias (todas en el scratchpad, carpeta r2f, nada en el proyecto): (a) ocho escenarios contra journal_seal.ps1 (truncar cola, borrar archivo de sellos, reescribir historia y re-sellar, carpetas con `\uXXXX`, validez JSON); (b) robocopy con archivo bloqueado y /R:1 /W:1; (c) robocopy con destino dentro del origen.
No ejecute DumpIt, WinPmem, dc3dd, ewfacquire ni el framework completo: tocan el equipo (driver, dispositivos). Donde dependo de su comportamiento lo marco "no verificable".
Convencion: F-xx/W-xx/S-xx son los identificadores de la primera auditoria (mia, de agente 1 y de agente 3). R-Fxx son hallazgos nuevos de esta segunda auditoria. No confundir con F-01..F-17 de RESULTADOS.txt, que es la numeracion de la bateria de pruebas del autor.
Referencias normativas: no tengo acceso al texto de ISO/IEC 27037, 27041, 27042 ni a SWGDE; no cito clausulas. Lo que afirmo de RFC 3227 y NIST SP 800-86/800-92 es de memoria y se marca.

---

## 1. Veredicto por correccion

| # | Correccion (id original) | Veredicto | Razon resumida |
|---|---|---|---|
| C1 | Guarda de sobrescritura en RAM (W-01/F-03) | VALIDA para el riesgo central; PARCIAL como "cierre total" | Cubre memdump.*, .bin y .json del nombre base; Enter da nombre unico. Residuales: R-F08, R-F09, R-F15 |
| C2 | Guarda de sobrescritura en imagen de disco (W-01) | VALIDA | Comprueba la carpeta de la imagen (no vacia = rechazo): cubre segmentos E01, logs y VERIFICACION |
| C3 | Guarda de sobrescritura en copia logica (W-01) | VALIDA | Carpeta no vacia o `<nombre>_robocopy.log` existente = rechazo |
| C4 | W-01 en el resto de modulos | NO CORREGIDA | VirtualBox/VMware siguen con carpeta por nombre de VM; VMware caliente y qemu permiten "Sobrescribir S" (R-F09) |
| C5 | robocopy /R:1 /W:1 (F-04) | VALIDA | Probado: archivo bloqueado -> `ERROR 32`, reintento 1 s, exit 9, el resto se copia (ver 3.2) |
| C6 | Rama de copia PARCIAL + testigo + hash (F-04) | PARCIAL | Principio correcto; faltan la via de aborto, el codigo real de robocopy y el resumen de conteos (R-F06, R-F07) |
| C7 | `:WARN_DEST_SAME_VOLUME` (F-03/W-06) | PARCIAL | Aceptable como advertencia con decision registrada; no detecta destino dentro del origen (R-F05) ni UNC al mismo equipo; en RAM solo mira la unidad del sistema |
| C8 | Sellado encadenado (F-01) | PARCIAL (mecanismo VALIDO; alcance y texto insuficientes) | Detecta edicion, borrado intermedio y reordenado (probado); no detecta truncado de cola ni reescritura total; no cubre los informes de hash (R-F01..R-F04) |
| C9 | Inventario por sesion y antes de :ACQUIRE (W-03, F-12) | PARCIAL | Cierra el caso :ACQUIRE; 20 llamadas directas a :LOG_CMD ejecutan antes de inventariar (R-F12) |
| C10 | Hash del codigo propio (W-04, F-12) | PARCIAL | Orquestador y 6 .ps1 incluidos; faltan Verificar-Sellos.bat, console_font.ps1, robocopy/powershell; sin manifiesto de referencia |
| C11 | Prueba de escritura en LOG_DIR (W-07) | PARCIAL | Solo al iniciar y solo LOG_DIR; no el diario por evidencia ni cambios posteriores |
| C12 | ACQ_DUR, TIMEDIFF, UTCNOW (W-05, W-09, W-10) | VALIDA | Correcciones aritmeticas simples; las 3 bateria F-12/F-13 pasan; el supuesto "<24 h" sigue declarado solo para marcas sin fecha |
| C13 | SANITIZE_SEG (S-07/W-12) | PARCIAL | Valido para caso/evidencia; MEM_NAME, IMG_NAME y LOG_NAME siguen sin sanear (R-F10) |
| C14 | Rutas con `!`, NoDefaultCurrentDirectoryInExePath, `-NoProfile`, GUID en temporales, cmd.exe absoluto (S-03, W-02, W-15, S-14) | VALIDA (por pruebas del autor) | Cubiertas por F-08/F-09 de la bateria; no las re-ejecute |
| C15 | Quoting Docker/ADB/Hyper-V/sonda VMDK (S-01, S-02, S-20, S-21) | VALIDA en lo probado (sonda VMDK, F-11); PLAUSIBLE en Docker/ADB | No hay prueba de Docker ni de dispositivo en la bateria: no verificable |

Nota sobre la bateria "17/17": ejecuta rutinas extraidas por etiqueta desde el .bat real (Get-Routine), lo cual es valido, pero NO prueba: /R:1 /W:1, la rama PARCIAL, la colision de nombre en copia logica ni en imagen, el inventario por sesion/hash del codigo, W-07, ni Docker/ADB. Y las pruebas F-15/F-16 no pueden correr contra el original (la rutina no existe), asi que el "antes" de la sobrescritura se acredita por lectura de codigo, no por ejecucion. Es una brecha de verificacion, no un defecto (R-F14).

---

## 2. Hallazgos nuevos (R-Fxx)

Severidad: MEDIO = puede llevar a una afirmacion incorrecta ante el tribunal o a perder/confundir evidencia en un uso razonable; BAJO = mejora o caso limite; INFORMATIVO = nota.

### R-F01 [MEDIO] El sellado no cubre la referencia de integridad de la evidencia
- Evidencia: `:JOURNAL_SEAL` (AMBARDFIR.bat ~15957-15964) sella solo Forensic_Journal_Global.log, Forensic_Commands.log, el diario raiz, el inventario TI_FILE y `<DEST>\Forensic_Journal.log`. El asiento de hash (linea 3257) registra la RUTA del informe, no el valor: `Hash SHA256 calculado (HashMyFiles) - <etiqueta>: <ruta del informe>`. Solo el hash de la imagen VMware en caliente (9618) y la verificacion dc3dd (2573, 2620) vuelcan el valor al diario.
- Fuera de la cadena: `*_hashes.txt`, `*_PARCIAL_hashes.txt`, `*_COPIA_PARCIAL.txt`, `*_robocopy.log`, logs de dc3dd/ewfacquire, `*_VERIFICACION.txt`, metadatos de DumpIt, Caso.txt.
- Impacto: el sello certifica el relato (diario) pero no el hash del que depende la prueba de integridad. Quien edite `_hashes.txt` y la evidencia no deja huella en el sello.
- Recomendacion: anadir esos archivos a AMB_SEAL_FILES (los de la evidencia actual, por comodin) o escribir el valor del hash en el diario. Mientras no se haga, documentarlo (seccion 4).

### R-F02 [MEDIO] El sello se emite ANTES del hash y de las acciones sobre la VM
- Evidencia: `:ACQUIRE` llama `:JOURNAL_SEAL` al final (15163); `:HASH_EVIDENCE` se ejecuta despues, ya de vuelta en el modulo (p. ej. 1158 para RAM, 1619 copia logica). Sus entradas (hash calculado, renuncia al hash, "COPIA PARCIAL") quedan tras el ultimo sello hasta el siguiente sello o hasta "Salir". Las 20 llamadas directas a `:LOG_CMD` (vmrun suspend/stop/snapshot, Stop-VM, hash VMware) no sellan.
- Impacto: si el operador cierra la ventana (el propio USO.md lo advierte) o el equipo falla tras hashear, las entradas mas importantes quedan sin sello. "Sellar tras cada adquisicion y al cierre" es un buen punto de control pero no el mejor momento.
- Recomendacion: sellar tambien al volver al menu tras `:HASH_EVIDENCE` y tras alteraciones del sujeto (suspend/snapshot). Costo: un powershell por sello (ya aceptado).

### R-F03 [BAJO] El verificador afirma mas de lo que comprueba
- Prueba propia (T1): se borro el ultimo sello de 3 y Verify respondio "RESULTADO: CORRECTO - ningun registro sellado ha cambiado y la cadena esta completa" (rc=0). Solo es cierto hasta el ultimo sello PRESENTE; el truncado de cola es indetectable sin el hash anotado.
- docs\USO.md dice "no falta ningun sello intermedio": esa redaccion es exacta. La cadena de salida del script no lo es.
- Recomendacion: cambiar el mensaje a "CONSISTENTE hasta el sello n.o N. La cadena no demuestra que no existan sellos posteriores: compare el hash final con el anotado".

### R-F04 [BAJO] Bug de decodificacion JSON en Verify
- Prueba propia (T6): una carpeta llamada `ubead` (ruta `...\ubead\Logs\a.log`) se sello bien, pero Verify informo "no se encuentra ..." porque `ConvertFrom-JsonString` interpreta `\\ubead` como escape unicode (primero deshace `\"`, luego `\uXXXX`, luego `\\`). Falso positivo con carpetas `u`+4 hex. Impacto bajo, pero un falso fallo del verificador es peor ante un tribunal que uno que no existe. Corregir decodificando en una sola pasada.
- Comprobado tambien: el archivo es JSONL valido (ConvertFrom-Json acepta cada linea).

### R-F05 [MEDIO] Copia logica con destino dentro del origen: recursion; el aviso no lo detecta
- Prueba propia: `robocopy src src\Evid\copia /E` (1 archivo, 1 subcarpeta) NO termino en 120 s; creo 39 niveles de `Evid\copia\Evid\copia\...` hasta ~258 caracteres. robocopy no lo evita.
- Con el destino por defecto (`<script>\..\Evidencias`) y origen `C:\` o un padre del arbol del script, esa situacion es la normal si el framework esta en C:. `:WARN_DEST_SAME_VOLUME` solo compara la letra y deja continuar con "S".
- Impacto: arbol anidado enorme, disco lleno, hash de basura y escritura masiva en el volumen analizado. No ejecute el flujo completo del framework: el comportamiento de robocopy esta probado, la composicion con el menu es por lectura de codigo.
- Recomendacion: BLOQUEAR (no avisar) cuando la ruta de destino normalizada empieza por la ruta de origen normalizada; o anadir `/XD "<destino>"`.

### R-F06 [MEDIO] Abortar la copia logica (CTRL+C) no marca como parcial ni hashea
- Evidencia: `RBC_ERR=2` (1568-1574) -> mensaje -> `pause` -> `MENU_ADQUISICION`. La rama PARCIAL (1575-1579) solo se toma con codigo distinto de 0 y distinto de 2. Queda una carpeta con contenido parcial, sin testigo ni hash, y el nombre queda bloqueado por la guarda (correcto) pero sin marca en disco.
- Es el mismo defecto que se quiso cerrar con la rama PARCIAL, en la otra puerta de salida.
- Recomendacion: enviar el codigo 2 tambien a `:ADQ_LOG_PARTIAL` con motivo "ABORTADA POR EL OPERADOR".

### R-F07 [BAJO] El testigo PARCIAL pierde el codigo real de robocopy y no resume conteos
- Evidencia: el comando se ejecuta como `robocopy ... & if errorlevel 8 (exit 1) else (exit 0)`; el testigo dice "codigo de error mapeado: 1". El 1 no es codigo de robocopy. No se distingue 8-15 (algun archivo fallo) de 16 (error grave). El unico detalle esta en el .log.
- Recomendacion: guardar `%errorlevel%` de robocopy antes de mapearlo y copiar al testigo la linea de totales (Total/Copiado/Omitido/ERROR) y las lineas `ERROR n` del log; hashear tambien el .log y el testigo (ver R-F01).

### R-F08 [MEDIO] RAM: error de la herramienta con archivo no vacio se declara "completado"
- Evidencia: tras `RAM_EL` (1064-1095) solo se evalua `==2`; luego solo `exist` y tamano > 0; despues "Volcado de RAM completado" (1155) y se hashea. Un exit 1 con volcado parcial no vacio pasa.
- La guarda W-01 evita atribuir un archivo ANTERIOR a la adquisicion nueva (cierra el escenario que describio la auditoria), pero no atribuir un archivo PARCIAL de la propia ejecucion.
- Mitigaciones existentes: Forensic_Commands.log marca `Estado: Error` y el diario compara tamano con la RAM declarada.
- Recomendacion: si `RAM_EL` no es 0, no usar la palabra "completado"; registrar "volcado con error de la herramienta (codigo N); archivo conservado, no se declara completo".

### R-F09 [MEDIO] W-01 no llega a VMware/VirtualBox; el mensaje "nunca se sobrescribe" solo es cierto en 3 modulos
- Evidencia: `VB_EVIDENCE=<dest>\VirtualBox\<VM>` (6170) y `VMW_EVIDENCE=<dest>\VMware\<VM>` (7490) usan solo el nombre de la VM: una segunda adquisicion de la misma VM entra en la misma carpeta; robocopy sustituye lo que cambio y omite lo "igual" (tamano y fecha), de modo que se mezclan dos adquisiciones. VMware en caliente (9386-9398) y conversion qemu (14849-14858) permiten "Sobrescribir? S".
- Hyper-V (marca de tiempo, 11464), Docker (sufijo `__N`, 13897-13905), VirtualBox disco (sufijo de tiempo, 6251-6258) y ADB (14468) si tienen proteccion.
- Impacto: coherente con lo preguntado ("carpetas de VM"). El texto "La evidencia existente nunca se sobrescribe" aparece en RAM, disco y copia logica; no debe generalizarse al proyecto.
- Recomendacion: sufijo de tiempo en la carpeta por adquisicion (patron Hyper-V) o rechazo si no esta vacia; quitar el "S" o registrarlo como sobrescritura de evidencia.

### R-F10 [BAJO] MEM_NAME / IMG_NAME / LOG_NAME sin sanear
- Evidencia: solo se quitan comillas (1003, 1795, 1458). Un nombre con `..\` o subcarpetas escribe fuera de la jerarquia del caso. La guarda compara la ruta literal, asi que no se elude, pero la evidencia puede acabar donde nadie la busca (el mismo riesgo que S-07 corrigio para caso/evidencia).

### R-F11 [BAJO] Alcance del aviso de volumen
- Solo compara letra de unidad (3.3): UNC hacia el mismo equipo (`\\localhost\C$`) no avisa; un punto de montaje carpeta dentro de C: da falso positivo; `subst` no se resuelve.

### R-F12 [BAJO] Inventario previo: cierre parcial
- `:TOOL_INVENTORY_ONCE` se llama en `:ACQUIRE` (15107, 15198) y en `:LOG_CMD` (16195). Las 20 llamadas directas a `:LOG_CMD` ejecutan la herramienta antes; si una es la primera accion de la sesion (p. ej. `vmrun suspend`, que ALTERA la VM), el inventario sigue siendo posterior.
- No se inventarian robocopy.exe (motor de la copia logica), powershell.exe, cmd.exe, console_font.ps1 ni Verificar-Sellos.bat (el verificador debe poder acreditarse a si mismo).
- El hash del `.bat` en ejecucion no demuestra que cmd interpreto ese contenido si el archivo se modifico durante la sesion (cmd relee el lote por posicion). Es una limitacion conocida del formato batch.
- Sin manifiesto de referencia (hash publicado del release) el inventario prueba "que codigo se uso", no "que era el codigo auditado".

### R-F13 [INFORMATIVO] Concurrencia en el sello
- Dos instancias sellando el mismo LOG_DIR pueden leer el mismo "ultimo sello" y bifurcar la cadena (AppendAllText sin bloqueo). Verify lo reportaria como "no se encadena". No probado.

### R-F14 [INFORMATIVO] Brecha de verificacion de la bateria
- Ver nota tras la tabla del punto 1.

### R-F15 [INFORMATIVO] Supuesto no verificable sobre DumpIt
- La guarda cubre `<base>.bin` y `<base>.json` porque el codigo asume que DumpIt fuerza esa extension y deja ese sidecar. No lo verifique (cargaria un driver). Si otra version escribe otro nombre, la guarda no lo vera. Tambien `<MEM_NAME>_hashes.txt` y `<MEM_NAME>_DumpIt_metadata.json` no se comprueban y el segundo se mueve con `move /Y` (sobrescribe).

### R-F16 [BAJO] Clausulas no verificadas siguen emitiendose en los registros
- docs\REFERENCIAS.md declara con honestidad que "7.1.4", "6.8", "7.1.6" no se contrastaron y que no deben citarse ante el tribunal. Pero el programa las escribe en documentos de la evidencia: el asiento BLOQUEADO (4364: "ISO/IEC 27037 7.1.4 exige medio de destino separado"), `_VERIFICACION.txt` (2647: "ISO/IEC 27037 6.9 y 7.1.5; ISO/IEC 27042 7.2; NIST SP 800-86 4.2.2; ACPO principios 1 y 3"), la cabecera del inventario (16391) y el texto de "dependencias residuales" (16458).
- REFERENCIAS.md tambien presenta "medio de destino distinto del origen" como "requisito/principio normativo". No puedo verificar que ISO/IEC 27037 lo exija con esas palabras; presentarlo como buena practica reconocida y como decision de diseno.
- Recomendacion: quitar los numeros de clausula del texto generado (dejar el nombre de la norma o nada).

---

## 3. Respuestas a las preguntas del director

### 3.1 Proteccion contra sobrescritura (RAM, disco, copia logica)
Si cierra el riesgo especifico (atribuir a una adquisicion nueva un archivo anterior de nombre repetido):
- RAM: rechazo de `MEM_NAME`, `<base>.bin` y `<base>.json`; Enter propone `memdump_<UTC>.raw` cuando ya hay algo. La bateria lo prueba (2 rechazos y nombre unico).
- Disco: la guarda esta a nivel de CARPETA de la imagen (`DEST\IMG_NAME` no vacia), no de archivo. Eso cubre segmentos E01 (.E01, .E02...), .001, logs de herramienta, `_Hashes.txt` y `_VERIFICACION.txt`, que viven dentro de esa carpeta (DEST pasa a ser esa carpeta, linea 1838). Es el diseno correcto y mas robusto que comprobar nombres.
- Copia logica: carpeta no vacia o `_robocopy.log` existente.
No cierra: carpetas de VM (R-F09), rama RAM con error de herramienta y archivo parcial (R-F08), nombres de salida de DumpIt fuera del supuesto .bin/.json (R-F15, no verificable), `_hashes.txt` y metadatos de RAM (R-F15), y nombres con `..` (R-F10). Una nota de uso: cuando se rechaza un nombre de imagen o de copia, el flujo vuelve a pedir el DESTINO, no solo el nombre (molesto, no incorrecto).

### 3.2 robocopy /R:1 /W:1 y la rama PARCIAL
- /R:1 /W:1 es correcto y defendible en copia de sistema vivo: el valor por defecto de robocopy (un millon de reintentos, 30 s) congela la adquisicion. Probado: con un archivo abierto en exclusiva, robocopy tardo 1,07 s, copio los demas, escribio `ERROR 32 (0x00000020) Copiando archivo ...` dos veces y salio con codigo 9 (8 de error + 1 de copiado). Debe documentarse que el archivo bloqueado NO se copia (hay que usar otra via: instantanea VSS, modo de respaldo /B, o una herramienta de lectura cruda) y que esas copias no son una instantanea consistente del volumen.
- Tratar >=8 como PARCIAL es correcto (robocopy documenta 0-7 exito y >=8 error). En un volumen vivo completo (C:\) lo esperable es precisamente PARCIAL: la documentacion no debe presentarlo como excepcion.
- Testigo `_COPIA_PARCIAL.txt` + hash de lo copiado + nombre bloqueado para reutilizar: practica defendible. Conserva lo obtenido, dice en claro que no es completo y no renombra la evidencia. Debe documentarse ademas: (a) codigo real de robocopy y conteos (R-F07); (b) lista de archivos FAILED con codigo Win32 (el .log los tiene: conservarlo, hashearlo y sellarlo); (c) que el hash es SOLO de lo copiado y no acredita completitud ni coincidencia con el origen (F-06 sigue sin corregir); (d) que el hash es opcional: `HASH_EVIDENCE` permite "no hash"; (e) que no se puede "completar" el mismo conjunto, solo hacer otra adquisicion con otro nombre; (f) que el testigo vive en la carpeta padre, no dentro de la copia: si se mueve solo la carpeta de evidencia, la marca se pierde. Y la via de aborto (R-F06).

### 3.3 `:WARN_DEST_SAME_VOLUME` (advertencia con confirmacion)
- Es defendible como decision del autor: en un allanamiento puede no haber otro medio. Puntos fuertes verificados: Enter = no continuar (re-pide el destino), la decision aceptada y la rechazada quedan en el diario, y no molesta con otro volumen ni UNC (test F-15). Debe quedar explicito que es DECISION DE DISENO, no requisito normativo, y que el disco fisico (imagen) es la unica via BLOQUEADA.
- Idoneidad por modulo:
  - Copia logica: adecuada para el volumen, pero insuficiente por R-F05 (destino dentro del origen debe bloquearse, no preguntarse).
  - KAPE: adecuada (lee de la unidad origen y escribe el contenedor, que puede sobrescribir espacio no asignado con versiones borradas de los propios artefactos). KAPE con `--vhdx` crea/monta un disco virtual en el host: otra huella que el aviso no cubre.
  - RAM: la advertencia es util pero el problema no es solo el volumen. Un volcado en el sistema vivo siempre altera: carga un driver, escribe temporales y artefactos de ejecucion, y conectar el medio de destino deja rastro en el equipo; el aviso solo cubre la parte evitable (sobrescribir espacio no asignado del volumen del sistema), y solo compara con `SystemDrive`: otro disco fijo del equipo no avisa. Ademas no hay comprobacion de espacio libre frente al tamano de la RAM antes de lanzar (se compara DESPUES), y llenar el volumen del sistema puede afectar al propio equipo mientras se adquiere lo mas volatil. Recomiendo que la documentacion diga: "La adquisicion de RAM es intrinsecamente invasiva; el framework minimiza la parte evitable (aviso de volumen), declara el driver, y no puede eliminar la huella de ejecucion y del medio de destino".
  - Red (UNC): exento por diseno; implica trafico de red y credenciales desde el equipo analizado. No es el caso por defecto.

### 3.4 Sellado encadenado (journal_seal.ps1)
Que GARANTIZA realmente (verificado con las pruebas del autor y las mias):
- Detecta la modificacion de cualquier byte de los registros ya sellados (F-04 bateria: rc=1) y el recorte del archivo ("MAS CORTO").
- Detecta la edicion de un sello (F-06), la eliminacion o el reordenado de un sello intermedio (F-05).
- Permite anexar al diario tras el sello sin falso positivo (F-03): sirve para registros de solo anexion.
- El archivo de sellos es JSONL valido y cada sello lleva host, cuenta, caso, evidencia, examinador, motivo, lista de archivos con bytes y SHA-256.

Que NO garantiza (probado o por construccion):
- Quien pueda escribir el diario Y el archivo de sellos puede reescribir la historia y re-sellar con el mismo script: lo hice (T3: editar dos lineas, borrar Forensic_Seals.jsonl, volver a sellar) y Verify dio "CORRECTO", rc=0. Solo un hash guardado fuera del equipo lo delata.
- Truncado de cola: borrar el ultimo sello (o los N ultimos) no se detecta (T1, rc=0).
- Borrar TODO el archivo de sellos: Verify responde "SIN SELLOS", rc=2 (distinto de 0, pero es un resultado y no una acusacion).
- Lo escrito antes del primer sello o entre sellos puede alterarse; entre dos sellos no hay orden por linea.
- El `utc` del sello viene del reloj local del equipo analizado. No prueba "cuando", solo "en este orden segun este reloj".
- No prueba que el diario sea veraz ni completo. Un sello certifica "esto es lo que habia", no "esto es lo que ocurrio".
- No cubre los informes de hash ni los logs de herramienta (R-F01), ni lo posterior al ultimo sello (R-F02).

Es honesto el texto de limitaciones del propio script? En lo que dice, si; esta incompleto. Reconoce que quien escribe en todos los archivos puede recalcular la cadena, que no protege lo posterior al ultimo sello y que no sustituye el hash de la evidencia. Le faltan: el truncado de cola (la salida del verificador incluso afirma "la cadena esta completa", R-F03), el reloj local, que sello y diario los produce el mismo proceso con los mismos privilegios, que el alcance es solo lo listado (R-F01), y que "no se ha modificado despues" supone que nadie con escritura rehizo la cadena. Propongo reemplazar el bloque "QUE DEMUESTRA/QUE NO DEMUESTRA" por el texto de la seccion 4.2.

Es correcto llamarlo "JSONL con cadena de hashes" ante el tribunal?
- Si, con precision: "archivo de sellos en formato JSONL, encadenado por hash SHA-256 (cada sello incluye el hash del anterior), que fija el estado (longitud y SHA-256) de los diarios en puntos de control". Es una cadena de hashes DE SELLOS, no de registros.
- No es correcto decir "logs JSONL" ni "registros encadenados" ni "cada entrada del log lleva hash": los diarios siguen siendo texto plano sin hash por linea. Tampoco "inmutable" ni "a prueba de manipulacion": es evidencia de manipulacion (tamper-evident) condicionada al anclaje externo.

Sellar tras cada adquisicion y al cierre, no por linea: suficiente? Es un punto de control razonable para una herramienta de adquisicion (un sello por linea no mejora la deteccion si no hay anclaje y encarece cada comando). Pero con dos condiciones: el anclaje y mover el momento del sello a despues del hash (R-F02). La ventana de vulnerabilidad es todo lo escrito despues del ultimo sello; con cierre abrupto puede ser lo mas importante.

Diario por evidencia, inventario y registro de comandos:
- Registro de comandos (Forensic_Commands.log): sellado (nivel caso). Inventario por sesion: sellado. Diario global: sellado. Diario de la evidencia: solo el de la evidencia ACTIVA (`DEST`); los de evidencias anteriores quedan con su ultimo sello. Cada sello guarda rutas absolutas: si se mueve la carpeta hay que usar -Remap, que admite un solo prefijo.
- Fuera: informes de hash, testigos, logs de herramienta, Caso.txt (R-F01).

Anclaje externo (anotar el hash en el formulario): recomendacion valida y barata, y es la unica que hace que el sello sea mas que autoconsistencia. Condiciones para que valga: anotar el hash del ULTIMO sello al cerrar, junto con el numero de sello; que lo firme quien adquiere y lo contraste una segunda persona; que una copia quede fuera del equipo y del medio de evidencia (si el formulario vive en la misma carpeta, no ancla nada); que se verifique despues en otro equipo. La transcripcion manual de 64 hexadecimales se presta a errores: pedir lectura cruzada. Ademas el formulario de cadena de custodia mencionado en la ayuda y en USO.md NO esta entre los archivos entregados que revise: debe existir o dejar de mencionarse.

Comparacion con practicas conocidas (sin requisitos normativos):
- Hash de los logs al cierre: lo que se hace ahora es un superconjunto (varios puntos de control encadenados), pero con el mismo punto debil: el hash vive donde viven los logs.
- Almacenamiento WORM (medio de una sola escritura, p. ej. DVD-R o almacenamiento con retencion/object lock): impide reescribir a nivel de soporte; mas robusto contra reescritura, y complementario, no sustituto. No esta implementado.
- Sello de tiempo RFC 3161 (Time-Stamp Protocol, no confundir con RFC 3227): una autoridad de sellado firma el hash con una hora de referencia independiente del equipo. Aporta lo que falta, "cuando existia ese hash", y no exige que el equipo analizado tenga red: se puede sellar el hash final desde otro equipo. No esta implementado.
- Firma digital del hash final con clave del perito fuera del equipo: aporta atribucion ademas de integridad. No implementada.
- Literatura sobre registros de auditoria encadenados (Schneier y Kelsey, 1999, "Secure audit logs to support computer forensics"; de memoria): la cadena detecta modificacion pero no truncado de cola sin un ancla; es el mismo limite hallado aqui. NIST SP 800-92 (gestion de logs) trata de proteger la integridad de logs, p. ej. con hash o soportes de una sola escritura: de memoria, no verifique la seccion.
Ninguna de estas practicas es un requisito que yo pueda citar; son opciones tecnicas.

### 3.5 Inventario por sesion y codigo propio (F-12 / W-03 / W-04)
- W-03: RESUELTO para `:ACQUIRE` (inventario antes de lanzar; nombre `Herramientas_SHA256_<UTC compacto>.txt`; cada asiento de comandos apunta al suyo con TI_FILE). Residual R-F12 (20 llamadas directas).
- W-04: RESUELTO en lo principal (AMBARDFIR.bat, wrapper, launch_noctrlc, journal_seal, hv_savedstate, PreAdquisicion-Cifrado, Listar-DiscosVM y DumpIt ARM64 aparecen). Faltan robocopy, powershell, cmd, console_font y el verificador.
- F-12 original: (a) diario mutable/sin hash -> PARCIAL por sellado; (b) inventario perezoso -> corregido salvo R-F12; (c) codigo propio -> corregido; (d) comentario falso sobre ACQ_GUID (linea 2841: "ACQ_GUID, que si aparece en los registros") sigue igual: ACQ_GUID solo da nombre al .tmp; corregir o registrarlo.
- Manifiesto de referencia: sigue ausente; publicar en el anexo de la tesis el SHA-256 de cada archivo del release v3.1 permitiria comparar. Sin eso, el inventario acredita "que se uso", no "que se audito".

---

## 4. Textos propuestos

### 4.1 Limitaciones conocidas (v3.1) - para docs\LIMITACIONES.md (docs\USO.md ya lo referencia y no existia al momento de la revision)

**Alcance y garantias**
1. Integridad: el hash prueba que el contenido no cambio desde que se calculo; no prueba que no cambio antes. El calculo del hash es OPCIONAL y admite MD5, SHA-1 o ninguno (menu [1]-[4]; SHA-256 es el valor recomendado y por defecto al pulsar Enter). Una adquisicion sin hash queda registrada como tal en el diario. (F-09)
2. Trazabilidad: los diarios son texto plano. Se sellan por puntos de control (tras cada adquisicion y al salir) con una cadena de hashes SHA-256 en Forensic_Seals.jsonl. El sello detecta modificaciones posteriores solo si el hash del ultimo sello se guardo fuera del equipo y del medio de evidencia. No detecta el borrado de los ultimos sellos ni la reescritura completa por quien controle todos los archivos. Lo escrito despues del ultimo sello no esta protegido. No cubre los informes de hash ni los logs de las herramientas. La hora es la del reloj del equipo analizado.
3. Los registros no son una cadena de custodia completa: no recogen precintos, traspasos ni firmas. Caso y evidencia pueden quedar como SIN_CASO/SIN_ID y el examinador es texto libre. (F-13)
4. Soporte: validado en Windows. No hay orquestador Linux (forensic.sh) ni modulo para hosts Linux. Del modulo ADB y de la adquisicion de disco fisico/RAM no constan ejecuciones reales en los registros aportados.

**Adquisicion en vivo**
5. RAM: la adquisicion carga un driver de kernel y escribe en el sistema analizado; no es no intrusiva. El framework avisa si el destino esta en la unidad del sistema, pero deja continuar. No se comprueba el espacio libre antes de lanzar. Un volcado con codigo de error de la herramienta y archivo no vacio puede figurar como completado en el diario (R-F08).
6. Destino en el mismo volumen: es advertencia con confirmacion, no bloqueo (salvo imagen de disco fisico, que SI se bloquea en el mismo disco). No detecta destino dentro del origen en copia logica (R-F05) ni UNC hacia el propio equipo.
7. Orden de volatilidad: solo la imagen de disco avisa si no hubo volcado de RAM previo; KAPE, copia logica, Docker y ADB no avisan. (F-16)
8. Huella: cada adquisicion crea y borra temporales en el TEMP del equipo analizado, lanza procesos PowerShell y puede abrir HashMyFiles; no se declara globalmente. (F-15)

**Copia logica y triaje**
9. La copia logica (robocopy) no es una instantanea: los archivos bloqueados no se copian y quedan como ERROR en el log (/R:1 /W:1); eso produce una copia PARCIAL, marcada con `<nombre>_COPIA_PARCIAL.txt`. El hash de lo copiado no acredita completitud ni coincidencia con el origen: el origen no se hashea. No se usan /B, /DCOPY:T ni /XJ: las marcas de tiempo de directorios, los flujos de datos alternativos y las uniones pueden no conservarse o seguirse. Abortar con CTRL+C deja contenido sin marca de parcial (R-F06). (F-05, F-06)
10. KAPE: en las ejecuciones de prueba del autor (ConsoleLog en Triaje\kape) el objetivo KapeTriage termino sin fase de copia ("already processed"); no se presentan como logrados los artefactos MFT, USN, Prefetch o SRUM mediante KAPE. No se registra la version de kape.exe ni el hash de los .tkape; solo se hashea el primer contenedor. (F-14)

**Imagen y verificacion**
11. dc3dd: el hash de "origen" es el del flujo leido, no una relectura del disco. "Origen estatico" es una declaracion del operador sin comprobacion tecnica (IsReadOnly, disco sin montar). Con origen vivo solo se afirma "transferencia integra", no copia fiel. (F-07, W-16)
12. Bloqueo de escritura por software (Set-Disk -IsReadOnly): mitigacion, no bloqueo fisico; no cubre las escrituras de montaje previas al bloqueo, no se vincula a la adquisicion ni protege el disco del sistema. (F-08)
13. ewfacquire: la etiqueta de menu dice "Comprimido" pero el comando usa `-c none`; no se ejecuta ewfverify; el hash posterior es del contenedor .E01. (F-10)
14. dd: sin hash ni conv=noerror; ante un error de lectura entrega una imagen truncada; la comprobacion de tamano usa el tamano del sistema de archivos, no el del dispositivo. (F-11)

**Salidas parciales y espacio**
15. QEMU y la adquisicion VMware en caliente, tras un fallo o aborto, dejan un archivo parcial con nombre de imagen completa. (S-05)
16. Los modulos de VM no comprueban espacio libre; un disco dinamico se expande al tamano virtual completo. (S-06)
17. Los flujos de un solo disco de VM no hashean el origen despues de copiar; solo el clon completo guarda hash PRE y POST del origen, y no los compara automaticamente. (S-04)
18. VMware y VirtualBox usan una carpeta por nombre de VM: una segunda adquisicion de la misma VM se mezcla con la anterior (R-F09).

**Docker y ADB**
19. Docker: solo export/cp/inspect/exec. No hay `docker logs` ni `docker save`. docker exec altera el contenedor y esta declarado.
20. ADB: extraccion logica, no hay aislamiento de red del dispositivo, no se hashea el arbol extraido antes de comprimir. (F-17)

**Referencias**
21. Los numeros de clausula de ISO/IEC 27037, 27042 y otros que aparecen en comentarios del codigo y en algunos archivos generados no se han contrastado con el texto oficial y no deben citarse. (F-18, R-F16)

### 4.2 Texto sustituto para journal_seal.ps1 (bloque QUE DEMUESTRA / QUE NO DEMUESTRA)

> QUE DEMUESTRA (si el hash del ultimo sello se anoto fuera del equipo): que los bytes de cada registro listado, tal como estaban al emitirse cada sello, no han cambiado desde entonces, y que la secuencia de sellos conservada es consecutiva y no ha sido alterada hasta el sello cuyo hash se anoto.
> QUE NO DEMUESTRA: (1) que no se hayan eliminado los ultimos sellos o rehecho toda la cadena: quien pueda escribir en los registros y en este archivo puede recalcularlo, y solo el hash anotado fuera del equipo lo revela; (2) que lo escrito entre sellos, antes del primero o despues del ultimo sea integro; (3) la hora: es la del reloj del equipo analizado; (4) que los registros sean veraces o completos; (5) nada sobre archivos no listados en cada sello, como los informes de hash o los registros de las herramientas; (6) la integridad de la evidencia, que depende de su propio hash. Este sello y los registros los produce el mismo proceso con los mismos privilegios.

Mensaje de Verify sugerido: "RESULTADO: CONSISTENTE hasta el sello N. Compare el hash final con el anotado en custodia; sin esa comparacion no se descarta el borrado de sellos posteriores."

### 4.3 Frase para la defensa oral (sellado)
"Los registros son texto plano. Cada adquisicion y el cierre generan un sello: el hash SHA-256 y la longitud de cada registro, encadenado con el sello anterior. Eso permite detectar cualquier cambio posterior si el hash final se anoto fuera del equipo. Por si solo, quien controle todos los archivos podria rehacer la cadena, y por eso el anclaje externo es parte del procedimiento."

---

## 5. Lo no corregido: estado y texto de limitacion

Resumen de estado (sin cambios en el diff para estos puntos):

| Id | Estado en v3.1 | Texto de limitacion |
|---|---|---|
| F-05 | Sin cambios (/COPYALL o /COPY:DAT, sin /B /DCOPY /XJ) | Limitacion 9 |
| F-06 | Sin cambios | Limitacion 9 |
| F-07 / W-16 | Sin cambios | Limitacion 11 |
| F-08 | Sin cambios | Limitacion 12 |
| F-09 | Sin cambios; menu [1] MD5 [2] SHA-1 [3] SHA-256 [4] No | Limitacion 1. Sin SHA-256 obligatorio, la diapositiva 12 y "SHA-256 sobre lo adquirido" deben reformularse (seccion 6) |
| F-10 | Sin cambios | Limitacion 13 |
| F-11 | Sin cambios | Limitacion 14 |
| F-13 | Sin cambios; el sandbox de pruebas registra `SIN_CASO`/`SIN_ID` | Limitacion 3 |
| F-14 (resto) | Solo -NoProfile y GUID; KapeTriage y version sin cambios | Limitacion 10 |
| F-15 | Sin cambios (huella global) | Limitacion 8 |
| F-16 | Sin cambios | Limitacion 7 |
| F-17 | Solo se cambio el quoting (S-21); no se hashea el arbol | Limitacion 20 |
| F-18 | Sin cambios en el codigo; REFERENCIAS.md lo reconoce | Limitacion 21; ademas R-F16 |
| S-04 | Sin cambios | Limitacion 17 |
| S-05 | Sin cambios | Limitacion 15 |
| S-06 | Sin cambios | Limitacion 16 |

Sobre F-09 (el autor NO lo autorizo): la defensa honesta es: "el hash es una decision del operador, el menu recomienda SHA-256 y registra si no se calculo; no es un requisito del framework". No debe afirmarse "cada artefacto se verifica con SHA-256". Dejo a salvo un hecho verificable: cuando no se calcula hash, el diario y el acta lo dicen explicitamente (3286, 3334); eso es una virtud real que si puede decirse.

---

## 6. Fe de erratas (diapositivas y material de defensa -> codigo v3.1)

Fuente: los 4 textos del scratchpad ("0 - Proyecto Final Forense", "Defensa-AMBARDFIR-Tribunal", "Guion-Presentacion", "Preparacion_Defensa_AMBARDFIR"). Estado: cada fila dice si SIGUE siendo falsa con v3.1.

| Diapositiva | Afirmacion | Correccion | v3.1 |
|---|---|---|---|
| Proyecto s11 | "logs JSONL con cadena de hashes SHA-256" | "Registros de texto plano, mas un archivo de sellos JSONL encadenado por hash que fija el estado de los registros en puntos de control (tras cada adquisicion y al salir)" | Parcialmente resuelta: ahora hay JSONL y cadena, pero en el archivo de sellos, no en los logs. Debe precisarse |
| Proyecto s18 | "registros encadenados" | "sellos encadenados de los registros" | Igual |
| Proyecto s11 | "forensic.sh (Linux)" | "Linux: trabajo futuro. Orquestador unico: AMBARDFIR.bat (Windows)" | Sigue falsa |
| Proyecto s2, s4, s5, s6 | "hosts Windows y Linux" (alcance, objetivo, muestra) | "Host Windows; Linux fuera del alcance validado" | Sigue falsa |
| Guion s7 | "sistemas Linux basados en Debian" | Retirar | Sigue falsa |
| Proyecto s4 | "Registrar automaticamente la cadena de custodia de cada adquisicion" | "Registrar automaticamente el diario y los comandos de cada adquisicion, con sellado encadenado por puntos de control; sin traspasos ni firmas" | Mejorada, sigue exagerada |
| Proyecto s4, s12, s18 | "garantizando su integridad", "cada artefacto se verifica con SHA-256", "hashing SHA-256" como garantia | "Con calculo de hash SHA-256 recomendado por el menu (opcional; MD5, SHA-1 o ninguno son posibles). La verificacion origen-copia solo existe en dc3dd (flujo) y ftkimager (--verify)" | Sigue falsa (F-09) |
| Proyecto s12 | "sin ... alterar la evidencia original" | "Sin escribir sobre el original; con alteraciones declaradas (driver de RAM, suspender VM, docker exec, huella en TEMP)" | Sigue exagerada |
| Proyecto s6 | "sin moviles" | "ADB incluido como extraccion logica, sin ejecucion registrada en los logs aportados" | Sigue inconsistente |
| Proyecto s9, s12 | "logs del daemon", "docker export / save" | "docker export, cp, inspect, exec. No hay docker logs ni docker save" (0 apariciones en el .bat) | Sigue falsa |
| Proyecto s9 | MFT, USN, Event Logs, Prefetch, SRUM (KAPE) | Condicionar a la ejecucion con KapeTriage; en los ConsoleLog reales de prueba no hubo fase de copia | Sigue no respaldada |
| Proyecto s10 | "versiones auditadas" | "Versiones de los binarios empaquetados; el inventario registra la version y SHA-256 de lo realmente ejecutado en cada sesion" (FTK, KAPE, DumpIt, WinPmem: solo hash, no version) | Aclarar |
| Proyecto s8, s13-s17 | "adquirio los discos y la memoria ... calculo los hashes" | Coherente con el escenario de pruebas; en el diario del autor el hash de VMware fue omitido por decision del operador en 4 entradas | Ajustar si se muestra el log |
| Guion s19 | "estan todos los comandos que se ejecutaron" | "Los comandos de adquisicion y hash. Hay invocaciones de robocopy y consultas de lectura que no pasan por el registro de comandos" (p. ej. robocopy en 7595, 8529, 8602, 8624, 11773) | Sigue falsa |
| Guion s20, Proyecto s15/s17 | "alteracion minima", "sin modificacion", "mismo instante exacto" al suspender | "Suspender ALTERA el sistema; la memoria corresponde al instante de la suspension" | Sigue exagerada |
| Defensa s3 | "30 ISO 27037, 10 RFC 3227 ... ya las implementaste" | Mencionar no es implementar: las menciones incluyen comentarios; no citar conteos | Sigue falsa |
| Defensa s12 | "Destino en disco separado (ISO 27037 7.1.4)" | "Imagen de disco: destino BLOQUEADO en el mismo disco. RAM, copia logica y KAPE: advertencia con confirmacion." No citar clausula | Parcial |
| Defensa s12 | "sin pedir acceso de escritura" | Solo verificable en qemu -U; no demostrable para el resto; Windows puede escribir al montar | Sigue no verificable |
| Defensa s12 | "NIST SP 800-131A los desaconseja" (MD5/SHA-1) | "MD5 y SHA-1 tienen colisiones practicas; SHA-256 es la eleccion conservadora" | Sigue no verificable |
| Defensa s6, Prep. | "docker logs" como herramienta | Retirar | Sigue falsa |
| Defensa s16 y Prep. s2 | "el diario ... comando exacto y version de la herramienta" | Verdadero para asientos de :ACQUIRE y 20 de :LOG_CMD directos (con "version no declarada" cuando no la hay) | Correcto con matiz |

Las correcciones al texto Hyper-V/VirtualBox (WMI vs cmdlets, VBoxManage) no son de mi especialidad y no las audite aqui.

---

## 7. Resumen de prioridades antes de la defensa

1. Documentar el texto de la seccion 4.1 (docs\LIMITACIONES.md aun no existia).
2. Corregir el mensaje de Verify (R-F03), tres lineas.
3. Anadir informes de hash y testigos al sello (R-F01) y sellar tras el hash (R-F02).
4. Bloquear destino-dentro-de-origen (R-F05).
5. Enviar el aborto de la copia logica a la rama PARCIAL (R-F06).
6. Corregir la fe de erratas (seccion 6) en las diapositivas.
7. Quitar numeros de clausula del texto generado (R-F16).
8. Preparar el formulario de custodia y la practica del anclaje externo.

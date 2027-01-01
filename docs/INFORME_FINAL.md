# Informe final: de la v3.0 a la v3.1.5

Proyecto de grado del Tecnólogo en Informática Forense (ITLA). Autor: Euclides Junior Ángeles Alcántara.

La v3.0 (agosto de 2026) era solo para Windows y no tenía manuales ni pruebas repetibles. Entre el 15/11 y el
31/12/2026 se auditó, se corrigió, se probó con adquisiciones reales y se añadió la versión para Linux. Este informe
resume cómo está hecho AMBARDFIR y qué cambió. Los objetivos, las decisiones y los diagramas están en
[PROJECT_OVERVIEW.md](PROJECT_OVERVIEW.md), y el detalle, en:

- [CHANGELOG.md](../CHANGELOG.md): cambios de cada versión;
- [INFORME_AUDITORIA.md](INFORME_AUDITORIA.md): hallazgos y su verificación;
- [INFORME_PRUEBAS.md](INFORME_PRUEBAS.md): pruebas y resultados;
- [LIMITACIONES.md](LIMITACIONES.md): lo que no hace o no se ha probado.

## 1. Cómo funciona

`AMBARDFIR.bat` (Windows) y `ambardfir.sh` (Linux) son menús que preparan, lanzan y registran herramientas de terceros.
En Windows, el arranque sigue estos pasos:

1. Rechaza una ruta con `!` y fija el PATH y la página de códigos UTF-8.
2. Comprueba si es administrador y, si no, pide elevación.
3. Se relanza aislado de CTRL+C (`launch_noctrlc.ps1`).
4. Pide el idioma, revisa el equipo y las herramientas, y pide caso, evidencia y examinador.
5. Crea `Evidencias\<CASO>\<EVIDENCIA>` y la carpeta `Logs\` del caso, y muestra el menú.

Cada adquisición pasa por la misma cadena:

1. El módulo comprueba el destino, el nombre y, donde está implementado, el espacio libre.
2. `:ACQUIRE` ejecuta el comando a través de `forensic_wrapper.ps1`, que recoge el código de salida real y gestiona
   CTRL+C.
3. El comando queda en `Forensic_Commands.log` y las decisiones del operador en el diario.
4. Se comprueba el resultado: tamaño, sectores ilegibles, archivos que faltan o comparación con el origen.
5. `:HASH_EVIDENCE` calcula los hashes y `:JOURNAL_SEAL` sella los registros.

La versión de Linux reparte esos pasos entre `lib/` (registro, hash y sellos) y `modulos/` (uno por menú). Los
sellos tienen el mismo formato en los dos sistemas.

## 2. Componentes

| Componente | Función |
|---|---|
| `Windows\AMBARDFIR.bat` | Programa principal (19 739 líneas en la v3.1.5) |
| `Sistema\lib\forensic_wrapper.ps1`, `launch_noctrlc.ps1` | Ejecución de las herramientas y control de CTRL+C |
| `Sistema\lib\journal_seal.ps1`, `Verificar-Sellos.bat` | Sellos de los registros y su verificación |
| `Sistema\lib\source_hash.ps1` | Hash del origen, relectura y comparación con la copia |
| `Sistema\lib\dest_volume.ps1`, `case_folder.ps1` | Disco real del destino y carpeta de cada caso |
| `Sistema\lib\vm_meta.ps1`, `hv_savedstate_to_raw.ps1` | Datos de las VMs y conversión de memoria de Hyper-V |
| `Sistema\lib\console_font.ps1` | Fuente de la consola |
| `Utilidades\Listar-DiscosVM.ps1`, `PreAdquisicion-Cifrado.ps1` | Lista de discos de VMs y revisión de cifrado |
| `Linux/ambardfir.sh`, `lib/`, `modulos/`, `verificar_sellos.sh` | Versión para Linux |

## 3. Qué se corrigió

La auditoría de la v3.0 no encontró defectos críticos. Entre los más importantes estaban:

- evidencia que se podía sobrescribir o atribuir a otra adquisición (W-01);
- ejecución de código a través del nombre de un disco virtual (S-01);
- unos «logs encadenados» que se anunciaban y no existían (F-01);
- robocopy sin límite de reintentos, que podía quedarse colgado (F-04);
- programas plantados en la carpeta actual que se ejecutaban en lugar de los de Windows (W-02).

Las pruebas reales sacaron después fallos que las simuladas no veían: KAPE constaba como completado sin haber copiado
nada (RR-05), la protección contra sobrescritura fallaba en la raíz de una unidad (RR-06), VirtualBox no reconocía el
estado de sus VMs (D-12) y los snapshots no se copiaban.

Las revisiones de diciembre buscaron casos en los que se daba por bueno algo sin haberlo comprobado. De ahí salen el
SHA-256 en todos los módulos, la copia lógica comparada archivo por archivo, la relectura del origen y las marcas de parcial.
La última, la v3.1.5, corrige en Windows los diarios que se escribían en la carpeta de otra evidencia o se quedaban sin
sellar.

## 4. Criterios forenses

- El destino en el mismo disco se bloquea en la imagen de disco. En los demás módulos se bloquea o se avisa, salvo
  en Docker, Android, la conversión con qemu-img, la memoria de VirtualBox y las VMs de KVM, donde no se comprueba.
- Se distingue una transferencia íntegra de una copia fiel, según si el origen estaba apagado o en uso.
- Las alteraciones inevitables se declaran: driver de RAM, suspensión de una VM, `docker exec`.
- Un hash demuestra que el contenido no cambió desde que se calculó. No demuestra por sí solo que el procedimiento no
  alterara el origen: para eso están el modo de solo lectura, la relectura y el diario.

Se aplican algunos principios de RFC 3227 (orden de volatilidad), ISO/IEC 27037 (alterar lo mínimo y documentar), NIST
SP 800-86 y NIST SP 800-101 Rev. 1. No se declara cumplir ninguna norma; ver [REFERENCIAS.md](REFERENCIAS.md).

## 5. Seguridad

- Los nombres de archivo, de caso y de VM se tratan como datos: se sanean o se pasan por variable, sin interpolarlos en
  un comando (S-01, S-02, S-20, S-21, N1).
- No se ejecutan programas de la carpeta actual ni el perfil de PowerShell del equipo (W-02, W-15).
- En cada sesión se guarda el SHA-256 de cada herramienta y del propio AMBARDFIR: en Windows, antes de la primera
  adquisición; en Linux, al arrancar (W-03, W-04).
- 56 binarios de terceros de la carpeta de pruebas no llevan firma digital. El manifiesto SHA-256 permite comprobar
  que son los mismos.

## 6. Resultados de las pruebas (v3.1.5)

Los de Linux y los sellos cruzados son del 26/12/2026, con la v3.1.4. La v3.1.5 no cambia el código de Linux ni
`journal_seal.ps1`, que es el que sella y verifica en Windows.

| | Resultado |
|---|---|
| Windows, estáticas | 7 de 7 |
| Windows, funcionales | 86 de 86 con las herramientas; en el repositorio, 83 y 3 no ejecutadas (necesitan `qemu-img`) |
| Linux, estáticas | 8 de 8 en Debian; 7 de 7 en Ubuntu, Oracle Linux 7.9, Fedora y Arch (sin shellcheck) |
| Linux, funcionales | 71 de 71 en las cinco |
| Linux, CTRL+C real | 5 de 5 en las cinco |
| Sellos entre Windows y Linux | 10 de 10 |

Hay adquisiciones reales sobre objetivos de prueba en los dos sistemas. No cubren todas las combinaciones. Quedan sin
probar un teléfono físico, Linux en un equipo físico y un disco físico conectado a una VM de Hyper-V, entre otras cosas
que recoge [LIMITACIONES.md](LIMITACIONES.md#sin-probar).

## 7. Uso de inteligencia artificial

La v3.0, de agosto de 2026, la hice sin IA. Desde el 15/11/2026 trabajé con Claude, de Anthropic, a través de Claude Code.

| | Qué se hizo |
|---|---|
| Elaboración | Claude escribió, a partir de mis instrucciones, los cambios de código de la v3.1 a la v3.1.5, la versión para Linux, los guiones de prueba, los seis informes de revisión (anexos A1 a A6) y la documentación de esas versiones |
| Asistencia | Lo usé también para buscar fallos, preparar y ejecutar las pruebas en mi equipo, consultar fuentes y contrastar la documentación con el código |
| Revisión | Claude revisó los arreglos en varias rondas. Encontró fallos reales, pero no es una revisión independiente: los arreglos los había escrito el mismo sistema |
| Validación humana | Decidí el alcance y qué publicar, y aprobé en mi equipo las acciones con permisos de administrador. |

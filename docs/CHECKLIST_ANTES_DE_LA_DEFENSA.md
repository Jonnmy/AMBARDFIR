# Lista para cuando decidas entregar o defender — AMBARDFIR v3.1

## Lo que solo puedes hacer tú

1. **Prueba de adquisición real, en laboratorio y como administrador.** Es lo único que ninguna prueba de esta auditoría cubrió. Usa una VM o un disco de prueba, nunca evidencia real:
   - volcado de RAM (DumpIt o WinPmem);
   - imagen de disco (dc3dd y E01 con `ewfverify`);
   - copia lógica con un archivo bloqueado (debe quedar marcada PARCIAL);
   - VMware en caliente y con la VM suspendida;
   - Docker, ADB y el bloqueo de escritura (**desbloquea el disco después**, el atributo persiste).
   Al terminar ejecuta `Verificar-Sellos.bat` sobre la carpeta `Logs` del caso y guarda los logs: son la evidencia de que funciona.
2. **Revisar las diapositivas corregidas** en `Diapositivas_corregidas_v3.1\` (lista en `CAMBIOS.md`). Ya están aplicadas las correcciones de la fe de erratas; los originales no se tocaron. Decide si mantienes la redacción original de los objetivos (si la fija tu anteproyecto) y revisa que el texto nuevo te resulte natural al exponer.
3. **Imprimir el formulario de custodia** (`docs\FORMULARIO_CADENA_CUSTODIA.md`) y practicar el anclaje: anotar el hash del último sello al salir.
4. **Decidir la publicación.** Necesito el destino (repositorio y si es privado). Git no está instalado en este equipo. Se sube solo `1_Repositorio_codigo`, nunca el paquete completo.
5. **Licencias de terceros** antes de publicar nada con binarios (KAPE, FTK Imager, DumpIt, VMware): ver `docs\HERRAMIENTAS_TERCEROS.md`.
6. Si vas a afirmar compatibilidad con Windows 7: probarlo en un Windows 7 real. Hoy solo hay un análisis estático (P-05); PowerShell 2.0 ya no se puede instalar en Windows 11.

## Lo que sigue documentado como limitación (no es un fallo oculto)

Hash opcional (SHA-256 no obligatorio, decisión tuya), sellado que necesita el anclaje externo, solo Windows, S-04, espacio en clones completos, copia lógica sin `/B /DCOPY /XJ`, bloqueo de escritura solo por software, `dd` sin `noerror`, ADB sin aislamiento de red. Lista completa en `docs\LIMITACIONES.md`.

## Qué no afirmar ante el jurado

- "Cada artefacto se verifica con SHA-256" (es opcional).
- "Logs JSONL" (son diarios de texto; el JSONL es el archivo de sellos).
- "No se altera la evidencia original" (hay alteraciones necesarias y declaradas).
- Números de cláusula de ISO/IEC 27037 (no se pudieron verificar).
- Que se probó la adquisición real, hasta que tú la hayas hecho.

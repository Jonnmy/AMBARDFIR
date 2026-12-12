# Lista para la entrega y la defensa — AMBARDFIR v3.1

Notas personales para preparar la defensa del proyecto. No forman parte de la documentación de uso.

## Pendiente

1. **Pruebas reales que faltan en Windows.** Ya se hicieron en real el volcado de RAM, las imágenes
   dc3dd y E01, la copia lógica con un archivo bloqueado, el disco lleno, KAPE y el bloqueo de
   escritura ([INFORME_PRUEBAS.md](../INFORME_PRUEBAS.md) §5). Siguen sin probarse en real VMware,
   VirtualBox, Hyper-V, Docker, ADB y la interrupción con CTRL+C. Si se prueban, usar una VM o un
   disco de prueba, nunca evidencia real, y guardar los registros y el resultado de
   `Verificar-Sellos.bat`.
2. **Diapositivas corregidas** en `Diapositivas_corregidas_v3.1\` (lista en `CAMBIOS.md`), según la
   [fe de erratas](FE_DE_ERRATAS_DIAPOSITIVAS.md). Los originales no se tocaron. Revisar que el texto
   nuevo resulte natural al exponer y decidir si se mantiene la redacción original de los objetivos.
3. **Formulario de custodia** ([FORMULARIO_CADENA_CUSTODIA.md](../FORMULARIO_CADENA_CUSTODIA.md)):
   imprimirlo y practicar el anclaje, es decir, anotar el hash del último sello al salir.
4. **Licencias de terceros** antes de compartir cualquier paquete con binarios (KAPE, FTK Imager,
   DumpIt, VMware): ver [HERRAMIENTAS_TERCEROS.md](../HERRAMIENTAS_TERCEROS.md). El repositorio de
   GitHub es privado y solo contiene código propio.
5. **Windows 7.** Si se va a afirmar compatibilidad, probarlo en un Windows 7 real. Hoy solo hay un
   análisis estático (P-05); PowerShell 2.0 ya no se puede instalar en Windows 11.

## Documentado como limitación, no como fallo oculto

Hash opcional (SHA-256 no obligatorio, por decisión del autor), sellado que necesita el anclaje
externo, S-04, espacio en clones completos, copia lógica sin `/B /DCOPY /XJ`, bloqueo de escritura
solo por software, `dd` sin `noerror` y ADB sin aislamiento de red. Lista completa en
[LIMITACIONES.md](../LIMITACIONES.md).

## Qué no afirmar ante el jurado

- "Cada artefacto se verifica con SHA-256" (es opcional).
- "Logs JSONL" (son diarios de texto; el JSONL es el archivo de sellos).
- "No se altera la evidencia original" (hay alteraciones necesarias y declaradas).
- Números de cláusula de ISO/IEC 27037 (no se pudieron verificar).
- Que en Windows se probaron en real los módulos de VMs, Docker y Android, o que la versión de
  Linux se probó fuera de WSL.

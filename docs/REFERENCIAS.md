# Referencias

Verificadas el 15/11/2026 en la fuente primaria indicada (título, autores, fecha y estado).
No se reproducen números de cláusula de ISO/IEC 27037: el texto completo es de pago y no se
pudo contrastar cláusula por cláusula (ver nota final).

## Normas y guías

1. **ISO/IEC 27037:2012**. *Information technology — Security techniques — Guidelines for
   identification, collection, acquisition and preservation of digital evidence*. ISO/IEC JTC 1/SC 27.
   1.ª edición, 2012. Su estado actual (vigente, revisada o sustituida) hay que consultarlo en la página de
   ISO: el 20/12/2026 no pude abrirla para comprobarlo.
   <https://www.iso.org/standard/44381.html>
   Uso en el proyecto: principios de identificación, recolección, adquisición y preservación;
   minimización de la alteración; documentación. No cubre la preparación forense ni el análisis.
2. **NIST SP 800-86**. Kent, K.; Chevalier, S.; Grance, T.; Dang, H. *Guide to Integrating Forensic
   Techniques into Incident Response*. NIST, agosto de 2006. DOI 10.6028/NIST.SP.800-86.
   <https://csrc.nist.gov/pubs/sp/800/86/final>
   Uso: proceso recolección–examen–análisis–informe; preservación de logs.
3. **NIST SP 800-101 Rev. 1**. Ayers, R.; Brothers, S.; Jansen, W. *Guidelines on Mobile Device
   Forensics*. NIST, mayo de 2014. DOI 10.6028/NIST.SP.800-101r1. Título, fecha, DOI y autoría
   verificados el 23/11/2026 en el catálogo de NIST (sustituye a SP 800-101 de 2007, de Jansen y Ayers).
   <https://csrc.nist.gov/pubs/sp/800/101/r1/final>
   Uso: el módulo ADB realiza una **extracción lógica** (nivel 2 de la clasificación de la guía),
   no física.
4. **RFC 3227 / BCP 55**. Brezinski, D.; Killalea, T. *Guidelines for Evidence Collection and
   Archiving*. IETF, febrero de 2002. <https://www.rfc-editor.org/info/rfc3227/>
   Uso: orden de volatilidad; no confiar en binarios del sistema analizado; documentación.

## Referencias citadas en el código (no verificadas durante la auditoría de la v3.1)

El código fuente menciona además ISO/IEC 27041:2015 (idoneidad de métodos), ISO/IEC 27042:2015
(análisis e interpretación), NIST SP 800-131A (transición de algoritmos criptográficos), NIST CFTT,
SWGDE y la *ACPO Good Practice Guide for Digital Evidence* (sus cuatro principios). Son referencias existentes y pertinentes, pero **los números de cláusula concretos que
aparecen en los comentarios del código (p. ej. "ISO/IEC 27037 7.1.4", "6.8", "7.1.6") no se han
podido contrastar** con el texto oficial y no deben citarse ante el tribunal sin comprobarlos. En cambio, los apartados de NIST SP 800-86 que
citan los anexos sí los comprobé el 20/12/2026 en el índice del PDF oficial: 3.1.1 *Identifying
Possible Sources of Data*, 3.1.2 *Acquiring the Data* y 4.2.2 *Data File Integrity*.

## Documentación de herramientas

- dc3dd, libewf (ewfacquire), FTK Imager CLI, DumpIt, WinPmem, KAPE, VBoxManage, vmrun,
  qemu-img, Docker CLI (`docker exec -w`, `-e`), Android `adb`: documentación oficial de cada
  fabricante (ver HERRAMIENTAS_TERCEROS.md).
- Microsoft: `robocopy` (parámetros `/R`, `/W`, `/COPYALL`, `/COPY:DAT`, códigos de salida 0–7 éxito
  y ≥8 error); `Set-Disk -IsReadOnly`; variable `NoDefaultCurrentDirectoryInExePath`.

## Nota sobre requisitos normativos

En la documentación del proyecto se distingue:
- **Requisito/principio normativo**: lo que las guías anteriores recomiendan (p. ej. orden de
  volatilidad, documentar toda alteración, medio de destino distinto del origen).
- **Recomendación técnica**: buenas prácticas generales (p. ej. SHA-256 frente a MD5/SHA-1).
- **Decisión de diseño propia**: p. ej. advertir —y no bloquear— cuando el destino de la RAM está
  en el volumen del sistema; sellar los registros por puntos de control y no por línea.

# Referencias

Guías y normas consultadas. Se comprobaron título, autores y fecha en la página de cada editor (15/11/2026).
Los textos completos de las normas ISO y UNE son de pago y no se han contrastado: AMBARDFIR no declara cumplir
ninguna.

## Normas y guías

1. **ISO/IEC 27037:2012**. *Information technology — Security techniques — Guidelines for
   identification, collection, acquisition and preservation of digital evidence*. ISO/IEC JTC 1/SC 27.
   1.ª edición, 2012. No se ha comprobado si sigue vigente o hay una edición posterior.
   <https://www.iso.org/standard/44381.html>
   Uso en el proyecto: principios de identificación, recolección, adquisición y preservación;
   minimización de la alteración; documentación. No cubre la preparación forense ni el análisis.
2. **NIST SP 800-86**. Kent, K.; Chevalier, S.; Grance, T.; Dang, H. *Guide to Integrating Forensic
   Techniques into Incident Response*. NIST, agosto de 2006. DOI 10.6028/NIST.SP.800-86.
   <https://csrc.nist.gov/pubs/sp/800/86/final>
   Uso: proceso recolección–examen–análisis–informe; preservación de logs.
3. **NIST SP 800-101 Rev. 1**. Ayers, R.; Brothers, S.; Jansen, W. *Guidelines on Mobile Device
   Forensics*. NIST, mayo de 2014. DOI 10.6028/NIST.SP.800-101r1.
   <https://csrc.nist.gov/pubs/sp/800/101/r1/final>
   Uso: el módulo ADB realiza una **extracción lógica** (nivel 2 de la clasificación de la guía),
   no física.
4. **RFC 3227 / BCP 55**. Brezinski, D.; Killalea, T. *Guidelines for Evidence Collection and
   Archiving*. IETF, febrero de 2002. <https://www.rfc-editor.org/info/rfc3227/>
   Uso: orden de volatilidad; no confiar en binarios del sistema analizado; documentación.

## Otras referencias citadas en el código

No se comprobaron en su fuente: ISO/IEC 27041:2015 (idoneidad de los métodos), ISO/IEC 27042:2015 (análisis e
interpretación), NIST SP 800-131A (transición de algoritmos criptográficos), NIST CFTT, SWGDE y la *ACPO Good
Practice Guide for Digital Evidence*.

El código cita las normas por su título; en un comentario queda una mención a los apartados 6 y 7 de ISO/IEC 27041,
sin contrastar. Los informes originales de la auditoría
([anexos](anexos/)) sí citan algunas cláusulas de ISO/IEC 27037, sin contrastar. Los apartados 3.1.1, 3.1.2 y 4.2.2
de NIST SP 800-86 que citan esos anexos se comprobaron en el índice del documento oficial.

## Documentación de herramientas

- dc3dd, libewf (ewfacquire), FTK Imager CLI, DumpIt, WinPmem, KAPE, VBoxManage, vmrun,
  qemu-img, Docker CLI (`export`, `cp`, `inspect`, `exec`), Android `adb`: documentación oficial de cada
  fabricante (ver [HERRAMIENTAS_TERCEROS.md](HERRAMIENTAS_TERCEROS.md)).
- Microsoft: `robocopy` (parámetros `/R`, `/W`, `/COPYALL`, `/COPY:DAT`, códigos de salida 0–7 éxito
  y ≥8 error); `Set-Disk -IsReadOnly`; variable `NoDefaultCurrentDirectoryInExePath`.

## Cómo se usan

En la documentación se distingue:
- **Principio de una guía**: lo que recomiendan las anteriores (p. ej. orden de
  volatilidad, documentar toda alteración, medio de destino distinto del origen).
- **Recomendación técnica**: buenas prácticas generales (p. ej. SHA-256 frente a MD5/SHA-1).
- **Decisión de diseño propia**: p. ej. advertir —y no bloquear— cuando el destino de la RAM está
  en el volumen del sistema; sellar los registros por puntos de control y no por línea.

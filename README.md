# Cardio app

Abra **Cardio_app.Rmd** en RStudio y pulse **Run Document**. En el equipo piloto puede abrir **Iniciar.cmd**. Mantenga la consola abierta durante la lectura.

Use una ventana y un lector por carpeta de datos. Introduzca la contraseña del PDF, confirme el ID y guarde antes de exportar o cerrar. El Excel incluye la última versión guardada de cada ID. La calidad 3 permite terminar sin conclusión. Revise las opciones sin código y las categorías de repolarización y ectopia antes del estudio.

## Instalación

Se requieren R con shiny, rmarkdown, knitr, processx y jsonlite, además de Pandoc y Python con pypdfium2, Pillow y openpyxl. El lanzador usa R 4.5.3 y el Pandoc de RStudio en Windows.

- KARDIA_PYTHON indica el ejecutable de Python. El valor predeterminado usa la instalación local de Codex.
- KARDIA_SOURCE indica la carpeta de PDF. Por defecto se usa ../Kardia. Use un PDF por ID con letras, números, guiones o guiones bajos.
- KARDIA_DATA indica la carpeta privada de lecturas. Por defecto se usa %LOCALAPPDATA%\KardiaPilot. Las versiones guardadas y las exportaciones no tienen cifrado propio. Use almacenamiento autorizado fuera de Git.

La contraseña permite abrir los PDF. Los informes pueden mostrar datos personales. Cierre el navegador y la consola al terminar.

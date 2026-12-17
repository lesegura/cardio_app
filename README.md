# Cardio app

Piloto local de Shiny para un lector de ECG Kardia. Consulte LEEME.txt para el flujo de lectura y las limitaciones.

En el equipo piloto abra Iniciar.cmd. Para otros equipos instale R con shiny, jsonlite y processx. Instale las dependencias de Python con python -m pip install -r requirements.txt. Defina KARDIA_PYTHON con la ruta absoluta del ejecutable de Python. Desde esta carpeta ejecute shiny::runApp(".", host="127.0.0.1") en R.

KARDIA_SOURCE indica la carpeta de PDF (por defecto ../Kardia). KARDIA_DATA indica una carpeta privada de escritura fuera del repositorio. Use rutas absolutas para ambas variables. No guarde informes, contraseñas ni resultados en Git. El archivo .gitignore solo permite los archivos de la aplicación. Revise los archivos nuevos antes de incorporarlos.

[Annotated source code](ANNOTATED_CODE.md)

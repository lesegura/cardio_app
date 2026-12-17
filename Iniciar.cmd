@echo off
cd /d "%~dp0"
set "RSTUDIO_PANDOC=C:\Program Files\RStudio\resources\app\bin\quarto\bin\tools"
"%LOCALAPPDATA%\Programs\R\R-4.5.3\bin\Rscript.exe" --vanilla -e "rmarkdown::run('Cardio_app.Rmd', shiny_args=list(host='127.0.0.1',launch.browser=TRUE))"
if errorlevel 1 pause

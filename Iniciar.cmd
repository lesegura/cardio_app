@echo off
cd /d "%~dp0"
"%LOCALAPPDATA%\Programs\R\R-4.5.3\bin\Rscript.exe" --vanilla -e "shiny::runApp('.',host='127.0.0.1',launch.browser=TRUE)"
if errorlevel 1 pause

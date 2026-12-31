@echo off
setlocal EnableDelayedExpansion
title MailWatch - instalace a propojeni licenci
rem cestu ke hre lze zadat jako parametr, jinak se skript zepta, kdyz vychozi neexistuje
set "WOW=%~1"
if not defined WOW set "WOW=C:\_GameZ\World of Warcraft"
if not exist "%WOW%\" set /p "WOW=Cesta ke slozce World of Warcraft: "

tasklist | findstr /I /B /L /C:"Wow.exe" /C:"WowT.exe" /C:"WowB.exe" /C:"WowClassic" >nul
if not errorlevel 1 (
  echo Bezi WoW. Zavri vsechny klienty WoW a spust skript znovu.
  pause
  exit /b 1
)

echo.
echo Verze hry v %WOW%:
set n=0
for /D %%V in ("%WOW%\_*_") do (
  if exist "%%V\WTF\Account" (
    set /a n+=1
    set "V!n!=%%V"
    echo   !n! = %%~nxV
  )
)
if %n%==0 (
  echo Nenasel jsem zadnou verzi hry se slozkou WTF\Account.
  pause
  exit /b 1
)
set /p "SEL=Cislo verze: "
set "GAME=!V%SEL%!"
if not defined GAME (
  echo Spatna volba.
  pause
  exit /b 1
)
set "ACC=%GAME%\WTF\Account"

rem --- instalace addonu, pokud lezi vedle skriptu ---
if exist "%~dp0MailWatch\MailWatch.toc" (
  xcopy /E /I /Y "%~dp0MailWatch" "%GAME%\Interface\AddOns\MailWatch" >nul
  echo Addon MailWatch nainstalovan do %GAME%\Interface\AddOns\MailWatch
)

echo.
echo Licence:
set m=0
for /D %%A in ("%ACC%\*") do (
  if /I not "%%~nxA"=="SavedVariables" (
    set /a m+=1
    set "A!m!=%%~nxA"
    echo   !m! = %%~nxA
  )
)
if %m% LSS 2 (
  echo Je tu mene nez 2 licence, neni co propojovat.
  pause
  exit /b 0
)
set /p "MS=Cislo HLAVNI licence - jeji SavedVariables budou sdilene: "
set "MASTER=!A%MS%!"
if not defined MASTER (
  echo Spatna volba.
  pause
  exit /b 1
)
set "MDIR=%ACC%\%MASTER%\SavedVariables"
if not exist "%MDIR%" mkdir "%MDIR%"

echo.
echo Vsechny ostatni licence napojim na %MASTER%.
echo Jejich puvodni SavedVariables prejmenuji na SavedVariables_zaloha.
set /p "OK=Pokracovat? A/N: "
if /I not "%OK%"=="A" exit /b 0

echo.
for /D %%A in ("%ACC%\*") do (
  if /I not "%%~nxA"=="SavedVariables" if /I not "%%~nxA"=="%MASTER%" call :link "%%~nxA"
)
echo.
echo Hotovo. Ve hre na kazde postave jednou otevri postovni schranku.
pause
exit /b 0

:link
set "NAME=%~1"
set "T=%ACC%\%NAME%"
dir /AL /B "%T%" 2>nul | findstr /X /I "SavedVariables" >nul
if not errorlevel 1 (
  echo   %NAME%: uz propojeno, preskakuji
  exit /b
)
if not exist "%T%\SavedVariables" goto mk
set "BK=SavedVariables_zaloha"
set k=1
:bk
if not exist "%T%\%BK%" goto bkok
set /a k+=1
set "BK=SavedVariables_zaloha%k%"
goto bk
:bkok
ren "%T%\SavedVariables" "%BK%"
if errorlevel 1 (
  echo   %NAME%: nelze prejmenovat SavedVariables, preskakuji
  exit /b
)
rem nastaveni addonu, ktere v hlavni licenci chybi, se do ni zkopiruji
robocopy "%T%\%BK%" "%MDIR%" /XC /XN /XO /NFL /NDL /NJH /NJS /NP >nul
:mk
mklink /J "%T%\SavedVariables" "%MDIR%" >nul
if errorlevel 1 (
  echo   %NAME%: CHYBA pri propojeni
) else (
  echo   %NAME%: propojeno
)
exit /b

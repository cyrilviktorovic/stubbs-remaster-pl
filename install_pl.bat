@echo off
setlocal
chcp 65001 >nul

set "SCRIPT_DIR=%~dp0"
set "PATCH_DIR=%SCRIPT_DIR%patch_files"
set "QUIET=0"
set "TARGET_DIR="
set "CANDIDATE_DIR="
set "DONOR_DIR="
set "DONOR_CANDIDATE="
set "INSTALL_MODE="
set "MODE_LABEL="

:parse_args
if "%~1"=="" goto :args_done
set "ARG=%~1"
if /I "%ARG%"=="/quiet" (
    set "QUIET=1"
) else if /I "%ARG%"=="/mode:full" (
    set "INSTALL_MODE=install_full"
) else if /I "%ARG%"=="/mode:text" (
    set "INSTALL_MODE=install_text"
) else if /I "%ARG:~0,7%"=="/donor:" (
    set "DONOR_DIR=%ARG:~7%"
) else if "%TARGET_DIR%"=="" (
    set "TARGET_DIR=%ARG%"
)
shift
goto :parse_args
:args_done

echo ============================================================
echo   Stubbs the Zombie (2021 Remaster) - Polska Lokalizacja
echo ============================================================
echo.

if not exist "%PATCH_DIR%\patcher_stubbs_pl.ps1" (
    echo [ERROR] Nie znaleziono folderu patch_files obok instalatora!
    if "%QUIET%"=="0" (
        echo Nacisnij dowolny klawisz, aby zakonczyc...
        pause >nul
    )
    exit /b 1
)

:: --- KROK 1: Folder Remastera 2021 ---
if not "%TARGET_DIR%"=="" (
    call :normalize_target
    if "%QUIET%"=="1" goto :validate_target
    set "CANDIDATE_DIR=%TARGET_DIR%"
    goto :confirm_target
)

for /f "usebackq delims=" %%P in (`powershell -NoProfile -ExecutionPolicy Bypass -File "%PATCH_DIR%\patcher_stubbs_pl.ps1" -Mode detect_remaster -PatchDir "%PATCH_DIR%"`) do (
    set "CANDIDATE_DIR=%%P"
)

if not "%CANDIDATE_DIR%"=="" (
    if "%QUIET%"=="1" (
        set "TARGET_DIR=%CANDIDATE_DIR%"
        call :normalize_target
        goto :validate_target
    )
    goto :confirm_target
)

if "%QUIET%"=="1" (
    echo [ERROR] Nie udalo sie automatycznie wykryc folderu gry!
    exit /b 1
)

echo Nie wykryto automatycznie gry Stubbs the Zombie (2021 Remaster).
goto :pick_target

:confirm_target
set "TARGET_DIR=%CANDIDATE_DIR%"
call :normalize_target
echo [Krok 1/3] Wykryto folder gry Stubbs the Zombie (2021 Remaster):
echo   "%TARGET_DIR%"
echo.
echo   [1] Uzyj tego folderu (Enter lub 1)
echo   [2] Wybierz inny folder
echo   [0] Anuluj
echo.
set "CHOICE="
set /p "CHOICE=Twoj wybor [1]: "
if defined CHOICE set "CHOICE=%CHOICE:"=%"
if "%CHOICE%"=="" goto :validate_target
if "%CHOICE%"=="1" goto :validate_target
if "%CHOICE%"=="2" goto :pick_target
if "%CHOICE%"=="0" (
    echo Instalacja anulowana.
    exit /b 0
)
echo Nieprawidlowy wybor, sprobuj ponownie.
echo.
goto :confirm_target

:pick_target
set "TARGET_DIR="
echo Otwieram okno wyboru folderu gry Stubbs the Zombie (2021 Remaster)...
for /f "usebackq delims=" %%P in (`powershell -NoProfile -Sta -ExecutionPolicy Bypass -File "%PATCH_DIR%\patcher_stubbs_pl.ps1" -Mode pick_folder -PatchDir "%PATCH_DIR%" -PromptText "Wybierz folder gry Stubbs the Zombie (2021 Remaster)"`) do (
    set "TARGET_DIR=%%P"
)
if not "%TARGET_DIR%"=="" (
    call :normalize_target
    goto :validate_target
)

:manual_target
echo.
echo Wpisz pelna sciezke do folderu gry Stubbs the Zombie (2021 Remaster) lub 0 aby anulowac:
set "TARGET_DIR="
set /p "TARGET_DIR=> "
if not defined TARGET_DIR goto :manual_target
set "TARGET_DIR=%TARGET_DIR:"=%"
if "%TARGET_DIR%"=="" goto :manual_target
if "%TARGET_DIR%"=="0" (
    echo Instalacja anulowana.
    exit /b 0
)
call :normalize_target
goto :validate_target

:validate_target
if not exist "%TARGET_DIR%\StubbsTheZombie.exe" (
    echo.
    echo [ERROR] Brak pliku StubbsTheZombie.exe w folderze:
    echo   "%TARGET_DIR%"
    if "%QUIET%"=="1" exit /b 1
    goto :pick_target
)
if not exist "%TARGET_DIR%\maps64\ui.map" (
    echo.
    echo [ERROR] To nie wyglada na Remaster 2021 - brak folderu maps64:
    echo   "%TARGET_DIR%"
    if "%QUIET%"=="1" exit /b 1
    goto :pick_target
)

:: --- KROK 2: Folder polskiego wydania z 2005 roku ---
if not "%DONOR_DIR%"=="" (
    call :normalize_donor
    if "%QUIET%"=="1" goto :validate_donor
    set "DONOR_CANDIDATE=%DONOR_DIR%"
    goto :confirm_donor
)

for /f "usebackq delims=" %%P in (`powershell -NoProfile -ExecutionPolicy Bypass -File "%PATCH_DIR%\patcher_stubbs_pl.ps1" -Mode detect_donor -PatchDir "%PATCH_DIR%"`) do (
    set "DONOR_CANDIDATE=%%P"
)

if not "%DONOR_CANDIDATE%"=="" (
    if "%QUIET%"=="1" (
        set "DONOR_DIR=%DONOR_CANDIDATE%"
        call :normalize_donor
        goto :validate_donor
    )
    goto :confirm_donor
)

if "%QUIET%"=="1" (
    echo [ERROR] Nie wykryto folderu polskiego wydania z 2005 roku. Uzyj parametru /donor:"sciezka".
    exit /b 1
)

echo.
echo [Krok 2/3] Wskaz folder z polskim wydaniem Stubbs the Zombie z 2005 roku.
goto :pick_donor

:confirm_donor
set "DONOR_DIR=%DONOR_CANDIDATE%"
call :normalize_donor
echo.
echo [Krok 2/3] Wykryto polskie wydanie z 2005 roku:
echo   "%DONOR_DIR%"
echo.
echo   [1] Uzyj tego folderu (Enter lub 1)
echo   [2] Wybierz inny folder
echo   [0] Anuluj
echo.
set "DCHOICE="
set /p "DCHOICE=Twoj wybor [1]: "
if defined DCHOICE set "DCHOICE=%DCHOICE:"=%"
if "%DCHOICE%"=="" goto :validate_donor
if "%DCHOICE%"=="1" goto :validate_donor
if "%DCHOICE%"=="2" goto :pick_donor
if "%DCHOICE%"=="0" (
    echo Instalacja anulowana.
    exit /b 0
)
echo Nieprawidlowy wybor, sprobuj ponownie.
goto :confirm_donor

:pick_donor
set "DONOR_DIR="
echo Otwieram okno wyboru folderu polskiego wydania Stubbs the Zombie (2005)...
for /f "usebackq delims=" %%P in (`powershell -NoProfile -Sta -ExecutionPolicy Bypass -File "%PATCH_DIR%\patcher_stubbs_pl.ps1" -Mode pick_folder -PatchDir "%PATCH_DIR%" -PromptText "Wybierz folder polskiego wydania Stubbs the Zombie (2005)"`) do (
    set "DONOR_DIR=%%P"
)
if not "%DONOR_DIR%"=="" (
    call :normalize_donor
    goto :validate_donor
)

:manual_donor
echo.
echo Wpisz pelna sciezke do folderu polskiego wydania z 2005 roku (lub 0 aby anulowac):
set "DONOR_DIR="
set /p "DONOR_DIR=> "
if not defined DONOR_DIR goto :manual_donor
set "DONOR_DIR=%DONOR_DIR:"=%"
if "%DONOR_DIR%"=="" goto :manual_donor
if "%DONOR_DIR%"=="0" (
    echo Instalacja anulowana.
    exit /b 0
)
call :normalize_donor
goto :validate_donor

:validate_donor
set "RESOLVED_DONOR="
for /f "usebackq delims=" %%P in (`powershell -NoProfile -ExecutionPolicy Bypass -File "%PATCH_DIR%\patcher_stubbs_pl.ps1" -Mode validate_donor -DonorDir "%DONOR_DIR%" -PatchDir "%PATCH_DIR%"`) do (
    set "RESOLVED_DONOR=%%P"
)
if "%RESOLVED_DONOR%"=="" (
    echo.
    echo [ERROR] Wskazany folder nie jest prawidlowym polskim wydaniem z 2005 roku!
    if "%QUIET%"=="1" exit /b 1
    goto :pick_donor
)
set "DONOR_DIR=%RESOLVED_DONOR%"

:: --- KROK 3: Wybor wariantu ---
if not "%INSTALL_MODE%"=="" goto :run_patcher
if "%QUIET%"=="1" (
    set "INSTALL_MODE=install_full"
    goto :run_patcher
)

:choose_mode
echo.
echo [Krok 3/3] Wybierz wariant polskiej lokalizacji:
echo.
echo   [1] Pelna polska wersja (domyslnie)
echo       Polski tekst, napisy, tekstury oraz polski dubbing
echo   [2] Wersja kinowa
echo       Polski tekst, napisy i tekstury (angielskie glosy)
echo   [0] Anuluj
echo.
set "MCHOICE="
set /p "MCHOICE=Twoj wybor [1]: "
if defined MCHOICE set "MCHOICE=%MCHOICE:"=%"
if "%MCHOICE%"=="" (
    set "INSTALL_MODE=install_full"
    goto :run_patcher
)
if "%MCHOICE%"=="1" (
    set "INSTALL_MODE=install_full"
    goto :run_patcher
)
if "%MCHOICE%"=="2" (
    set "INSTALL_MODE=install_text"
    goto :run_patcher
)
if "%MCHOICE%"=="0" (
    echo Instalacja anulowana.
    exit /b 0
)
echo Nieprawidlowy wybor.
goto :choose_mode

:run_patcher
set "MODE_LABEL=Pelna polska wersja"
if /I "%INSTALL_MODE%"=="install_text" set "MODE_LABEL=Wersja kinowa"
echo.
echo Gra (2021 Remaster)    : "%TARGET_DIR%"
echo Polskie wydanie (2005) : "%DONOR_DIR%"
echo Wybrany wariant        : %MODE_LABEL%
echo.

powershell -NoProfile -ExecutionPolicy Bypass -File "%PATCH_DIR%\patcher_stubbs_pl.ps1" -Mode "%INSTALL_MODE%" -GameDir "%TARGET_DIR%" -DonorDir "%DONOR_DIR%" -PatchDir "%PATCH_DIR%"
if errorlevel 1 goto :err

echo.
echo ============================================================
echo   Polska lokalizacja zostala pomyslnie zainstalowana!
echo ============================================================
echo.
echo   - Napisy dialogowe mozna wlaczyc w menu: USTAWIENIA -^> GRAFIKA I DZWIEK -^> NAPISY.
echo   - Aby przywrocic oryginalne pliki gry, uruchom uninstall_pl.bat.
echo.
if "%QUIET%"=="0" (
    echo Nacisnij dowolny klawisz, aby zakonczyc...
    pause >nul
)
exit /b 0

:err
echo.
echo [ERROR] Nie udalo sie zainstalowac lokalizacji.
echo Upewnij sie, ze gra jest zamknieta i masz uprawnienia zapisu do folderu gry.
if "%QUIET%"=="0" (
    echo Nacisnij dowolny klawisz, aby zakonczyc...
    pause >nul
)
exit /b 1

:normalize_target
set "TARGET_DIR=%TARGET_DIR:"=%"
if "%TARGET_DIR:~-1%"=="\" set "TARGET_DIR=%TARGET_DIR:~0,-1%"
exit /b 0

:normalize_donor
set "DONOR_DIR=%DONOR_DIR:"=%"
if "%DONOR_DIR:~-1%"=="\" set "DONOR_DIR=%DONOR_DIR:~0,-1%"
exit /b 0

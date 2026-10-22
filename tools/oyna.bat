@echo off
rem Insiders oyun baslatici (IS-115; test-3 protokolu A/H.2). Build klasorunde Insiders.exe'nin yaninda durur (export kopyalar).
rem Cift tiklayin, adinizi yazin: oyun --log-on-exit=kayit-AD.json ile acilir. Oyunu her zaman Esc, Cik ile kapatin; kapaninca
rem kayit-AD.json bu klasore yazilir (oyun kapanana kadar bu pencere acik kalir). Kisisel veri yok: oyun olaylari ve olcumler.
rem Ad dosya adina guvenli hale getirilir: harf/rakam/-/_ kalir, Turkce harfler sadelesir (Ayse Nur -> aysenur), en cok 24 harf, bossa "oyuncu".
rem Ayni adla eski bir kayit varsa kayit-AD.onceki.json adiyla saklanir (ustune yazilmaz).
rem Kullanim: oyna.bat [ad] [lite]  - ad verilmezse sorulur; ikinci arguman "lite" = --low-gfx (dusuk grafik, lite sis shader'i).
rem Not: dosya ASCII'dir (cmd kod sayfasi), goto yok. INSIDERS_EXE ortam degiskeni exe yolunu degistirir (yalniz test icin).
setlocal EnableExtensions
cd /d "%~dp0"
set "EXE=%INSIDERS_EXE%"
if not defined EXE set "EXE=%~dp0Insiders.exe"
if not exist "%EXE%" (
	echo Insiders.exe bulunamadi. Bu dosyayi oyun klasorune, Insiders.exe'nin yanina koyun.
	echo Insiders.exe not found. Put this file next to Insiders.exe in the game folder.
	pause
	exit /b 1
)
set "AD=%~1"
if not defined AD set /p "AD=Adinizi yazin (ornek: anna) / Type your name (e.g. anna): "
set "SAFE="
for /f "delims=" %%n in ('powershell -NoProfile -NonInteractive -Command "$s=[string]$env:AD; $s=$s.Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}','' -replace [string][char]0x131,'i'; $s=$s.ToLowerInvariant() -replace '[^a-z0-9_-]',''; if ($s.Length -gt 24) { $s=$s.Substring(0,24) }; $s"') do set "SAFE=%%n"
if not defined SAFE set "SAFE=oyuncu"
set "GFX=%~2"
if not defined GFX set "GFX=h"
set "EXTRA="
for %%g in (e y evet yes lite) do if /i "%GFX:"=%"=="%%g" set "EXTRA=--low-gfx"
set "LOG=kayit-%SAFE%.json"
if exist "%LOG%" move /y "%LOG%" "kayit-%SAFE%.onceki.json" >nul
echo Oyun aciliyor: %LOG% %EXTRA%
echo Oyunu Esc, Cik ile kapatin; bu pencereyi kapatmayin. / Quit with Esc, Quit; keep this window open.
start "" /b /wait "%EXE%" -- --log-on-exit=%LOG% %EXTRA%
if exist "%LOG%" echo Kayit yazildi: %LOG%
if exist "%LOG%" echo Bu dosyayi gelistiriciye gonderin. / Send this file to the host.
if not exist "%LOG%" (
	echo Kayit yazilamadi: %LOG% yok. Oyunu Esc, Cik ile mi kapattiniz? Gorev yoneticisiyle kapatilinca kayit yazilmaz.
	echo No log written: %LOG% is missing. Quit with Esc, Quit - closing from Task Manager writes no log.
	pause
	exit /b 1
)
endlocal

@echo off
rem Insiders performans dokumu (IS-067; mimari.md S6 --perf). Build klasorunde Insiders.exe'nin yaninda durur
rem (tools/export.sh kopyalar). Cift tiklayin: oyun iki kez (~25 sn + ~25 sn) kendi kendine acilip kapanir, ayni klasore
rem perf_BILGISAYARADI_full.json ve perf_BILGISAYARADI_lite.json yazar; iki dosyayi gelistiriciye gonderin. Kisisel veri yok: GPU/surucu adi, ekran
rem cozunurlugu ve kare olcumleri. Ilk kez host olunca Windows Guvenlik Duvari sorarsa "Ozel aglar"a izin verin.
rem Ayar: PERF_SECONDS (olcum penceresi, sn; varsayilan 20). Not: dosya ASCII'dir (cmd kod sayfasi), goto yok.
rem IS-075: ikinci tur --low-gfx (lite sis shader'i; ekran okumasiz). Ayni sahne, ayni sure.
rem KARAR KURALI (KR-023): herhangi bir makinede full-lite kare p95 >= 2 ms ya da (full p95 > 16,7 ms ve lite <= 16,7 ms)
rem -> varsayilan lite; aksi halde full. (Alanlar: render.frame_ms.p95, render.fog_shader.)
setlocal
cd /d "%~dp0"
if "%PERF_SECONDS%"=="" set PERF_SECONDS=20
set /a PERF_QUIT=%PERF_SECONDS%+4
set "PERF_FULL=%~dp0perf_%COMPUTERNAME%_full.json"
set "PERF_LITE=%~dp0perf_%COMPUTERNAME%_lite.json"
if not exist "Insiders.exe" (
	echo Insiders.exe bulunamadi. Bu dosyayi build klasorune, Insiders.exe'nin yanina koyun.
	pause
	exit /b 1
)
if exist "%PERF_FULL%" del "%PERF_FULL%"
if exist "%PERF_LITE%" del "%PERF_LITE%"
echo Insiders performans olcumu: iki tur, her biri yaklasik %PERF_QUIT% sn. Pencere kendiliginden kapanacak; dokunmayin.
echo Tur 1/2: normal grafik
start "" /wait "Insiders.exe" -- --host --port=7787 --name=perf --perf --perf-seconds=%PERF_SECONDS% --quit-after=%PERF_QUIT% --dump="%PERF_FULL%"
echo Tur 2/2: dusuk grafik (--low-gfx)
start "" /wait "Insiders.exe" -- --host --port=7787 --name=perf --perf --perf-seconds=%PERF_SECONDS% --quit-after=%PERF_QUIT% --low-gfx --dump="%PERF_LITE%"
if exist "%PERF_FULL%" if exist "%PERF_LITE%" (
	echo Bitti: %PERF_FULL%
	echo        %PERF_LITE%
	echo Bu iki dosyayi gelistiriciye gonderin. Tesekkurler!
)
if not exist "%PERF_FULL%" (
	echo Dokum yazilamadi. Insiders.console.exe ile ayni komutu calistirip ciktiyi gonderin:
	echo Insiders.console.exe -- --host --perf --quit-after=%PERF_QUIT% --dump="%PERF_FULL%"
)
if not exist "%PERF_LITE%" (
	echo Dusuk grafik dokumu yazilamadi. Insiders.console.exe ile deneyin:
	echo Insiders.console.exe -- --host --perf --low-gfx --quit-after=%PERF_QUIT% --dump="%PERF_LITE%"
)
pause

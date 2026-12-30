============================================================
  Stubbs the Zombie in Rebel Without a Pulse (2021 Remaster)
  Polska Lokalizacja — Automatyczny Instalator
============================================================

Jak to działa:
  Ten pakiet (~165 KB) NIE zawiera żadnych chronionych prawem autorskim
  plików dźwiękowych, tekstur ani plików binarnych gry. Zamiast tego
  lokalnie na Twoim komputerze w kilka sekund automatycznie przenosi
  polską lokalizację z Twojej własnej kopii polskiego wydania gry
  Stubbs the Zombie z 2005 roku do wydania Remaster 2021:

  - Tekst i napisy (876/876 linii) — dopisywane jako nowa tabela „polish”
    do pliku localization.bin w folderze Remastera 2021:
    * 384 linie menu i HUD pobierane bezpośrednio z plików maps\*.map
      wydania 2005 (konwersja CP1250 -> UTF-8),
    * 492 nowe linie wprowadzone w Remasterze 2021 (współczesne kontrolery,
      tryb współpracy, ustawienia oraz wszystkie 232 napisy dialogowe).
  - Polskie tekstury ekranów, napisów w świecie gry i interfejsu —
    pobierane z plików maps\*.map wydania 2005, powiększane 2x (Catmull-Rom)
    i kodowane w locie do formatu DXT1/DXT3 Remastera 2021.
  - Pełny polski dubbing i synchronizacja ust (lip-sync) — opcjonalnie
    (domyślnie włączone), kopiowane bezpośrednio z plików maps\*.map
    wydania 2005 bez stratnej rekompresji.

Wymagania:
  1. Zainstalowana gra Stubbs the Zombie (Remaster 2021).
  2. Własna kopia polskiego wydania Stubbs the Zombie z 2005 roku na dysku
     (wystarczy folder z plikami maps\*.map).

Instalacja:
  1. Uruchom install_pl.bat.
  2. Potwierdź wykryty folder Remastera 2021 lub wskaż go ręcznie.
  3. Potwierdź lub wskaż folder polskiego wydania z 2005 roku.
  4. Wybierz wariant:
       [1] Pełna polska wersja (domyślnie) — tekst, napisy, tekstury
           i pełny polski dubbing.
       [2] Wersja kinowa — tekst, napisy i tekstury (angielskie głosy).
  5. Napisy dialogowe włączysz w menu gry:
     USTAWIENIA -> GRAFIKA I DŹWIĘK -> NAPISY.

Odinstalowanie:
  Uruchom uninstall_pl.bat (nie wymaga już folderu wydania 2005) —
  program w kilka sekund przywróci pliki Remastera 2021 bit-w-bit.

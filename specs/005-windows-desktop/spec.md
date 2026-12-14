# Solaranlage für Windows

Die Windows-Ausgabe nutzt dasselbe Flutter-Dashboard und dieselben lokalen Leseabfragen wie die Android-App. Sie wird zunächst als portables x64-ZIP für Windows 10 und 11 angeboten.

## Abnahme

- Das entpackte Paket startet über `Solaranlage.exe` und enthält die Flutter-Laufzeit, die Plug-ins und SQLite.
- RCT Power, Huawei SUN2000 direkt oder über Huawei EMMA und die unterstützte Huawei-Wallbox lassen sich im selben privaten Heimnetz einrichten. Bei mehreren privaten Netzwerken lässt sich die RCT-Adresse manuell angeben.
- Live-Werte und der lokale Verlauf sind verfügbar. Nach einem Neustart bleiben Profile und Messwerte lesbar, auch wenn die Anlage gerade offline ist.
- Native Dateidialoge erlauben CSV-Export sowie das Exportieren und Einlesen von Sicherungen. Android und Windows verwenden dasselbe Sicherungsformat.
- Ein GitHub-Actions-Lauf auf Windows prüft die Dart-Tests, erstellt das x64-Paket und startet die EXE kurz. Der Vergleich mit realen Anlagendaten erfolgt separat auf einem Windows-PC im Heimnetz.

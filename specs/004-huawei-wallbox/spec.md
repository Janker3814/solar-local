# Huawei, Wallbox und Übersicht

## Ziel

Eigene RCT- und Huawei-Anlagen lokal auslesen und die Energieübersicht verständlicher darstellen. Eine über EMMA erkannte oder direkt eingerichtete Huawei-Wallbox zeigt verfügbare Ladeleistung und Phasenwerte. Bestehende RCT-Einrichtungen und Archive bleiben verfügbar.

## Akzeptanz

- Die Einrichtung findet RCT Power, SUN2000 und Huawei EMMA über ihre lokalen Standardschnittstellen. IP, Port und Geräteadresse lassen sich auch manuell eingeben. Fehlerhafte Eingaben starten keine Abfrage.
- Modbus-Abfragen verwenden FC03 für feste Register und FC2B zum Lesen der Huawei-Geräteliste. Fremde Modellnamen, ungültige Antworten und nicht plausible Pflichtwerte werden verworfen.
- Netzimport und Batterieentladung sind positiv. Null und unbekannt bleiben unterscheidbar. Ein fehlender Zähler in der Direktverbindung verhindert die Ableitung einer Hausleistung.
- Profilwechsel, App-Neustart und Sicherungswiederherstellung erhalten Transportparameter. Fehlgeschlagene Verbindungen ersetzen keine bestehenden Profile oder letzten Messwerte.
- Die App erkennt eine über EMMA eingebundene Huawei-Wallbox und zeigt sie in der Anlagenübersicht. Für direkt angebundene Wallboxen gibt es die Northbound-Schnittstelle mit eigener Suche und Konfiguration. Die Verbindung dient der Überwachung.
- Hintergrundzustand stoppt periodische Abfragen; gleichzeitige Abrufe desselben Monitors überlappen nicht.
- Farbige Übersicht mit Solarleistung, AC-Tagesertrag, Batterie-SOC, Energiefluss, Wallbox und Zeit bis zum nächsten Abruf. Lesbar in hellem/dunklem Modus bei schmaler Breite und großer Schrift.
- Keine Hardwarekompatibilität ohne erfolgreichen Gerätevergleich behaupten.

## Umsetzung

Eigener Modbus-TCP-Lesetransport, Adapter für SUN2000, EMMA und die direkte Wallbox sowie ein Wallboxmonitor. Verbindungseinstellungen pro Geräteprofil werden als gemeinsamer Preference-Wert gespeichert und beim Lesen migriert. Die App verwendet das bestehende Energiearchiv und dessen Format.

## Prüfung

Synthetischer TCP-Server für fragmentierte Antworten, Skalierung und Richtungen, fehlende Register und Offline-Status, unzulässige Frames und Timeout. Monitortests für Migration, Profilwechsel, Sicherungsdaten, fehlgeschlagene Verbindungen und serialisierte Wallboxabfragen. Widgettests für Einrichtung und große Schrift. Analyse, vollständige Testsuite und Android-Release-Build. Hardwareabnahme separat, siehe docs/huawei-protocol.md.

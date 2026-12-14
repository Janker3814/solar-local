# Review der App

## Bereits gute Grundlagen

Gerätekommunikation, Monitorzustand, SQLite-Archiv und Darstellung sind getrennt. Abrufe überlappen nicht. Die vorhandenen RCT-Fixtures prüfen unter anderem CRC, fragmentierte Frames, verspätete optionale Antworten und Nullwerte. Das Archiv unterscheidet Ablesezeitpunkt und Fünf-Minuten-Intervall, bewahrt Offlinewerte und kann Daten exportieren/sichern. Das sind brauchbare Grundlagen für weitere Hersteller.

## In diesem Branch verbessert

- **Herstellergebundene Einrichtung:** Pro Geräteprofil werden Hersteller und Transportparameter gespeichert, bei Huawei über den separaten SUN2000-Adapter verwendet und mitgesichert. Bestandsprofile benötigen keine Neueinrichtung. Geräteidentität wird vor einem Profilwechsel geprüft.
- **Messsemantik:** Huawei-Vorzeichen, Skalierung und Online-Status werden an der Protokollgrenze normalisiert. AC-Ertrag ist vom PV-Ertrag getrennt. Keine Ableitung von Batteriekapazität in Ah aus kWh. Unbekannte Werte werden nicht zu Null.
- **Wallbox:** Anzeige aus EMMA oder über den separaten Reader für die Direktanbindung. Die App übernimmt die gemeldete Hausleistung und zeigt die Wallboxleistung zusätzlich als eigene Kennzahl. Bei direkter Verbindung werden die Einstellungen erst nach erfolgreichem Lesen gespeichert.
- **Übersicht:** Farbiger Energiefluss mit Wallbox, aktuellem Batterie- und Netzstatus sowie Zeit bis zum nächsten Abruf. Tageswerte und technische Details stehen getrennt darunter.
- **Fehler beim Laden von Profilen:** Neue gespeicherte Profilstrukturen werden geprüft, bevor der Monitor sie übernimmt. Fehlerhafte JSON-Strukturen führen zu einer verständlichen Fehlermeldung statt einem Typfehler.

## Sinnvolle nächste Schritte

1. **Hardwareabnahme erweitern:** Die EMMA-Anbindung wurde mit zwei SUN2000 und einer SCharger geprüft. Für die direkte SCharger-Schnittstelle und die Anzeige während eines aktiven Ladevorgangs steht eine Hardwareprüfung aus.
2. **RCT-Abfragezeit begrenzen:** Viele optionale OIDs können jeweils 650 ms warten. Das kann das einstellbare 15-Sekunden-Intervall übersteigen. Unterstützte Werte nach bestätigten Gerätefähigkeiten gruppieren oder seltener lesen; fehlende Werte weiter als unbekannt behandeln. Eine Gesamtdauergrenze wäre sinnvoll.
3. **Gerätesuche transparenter:** Die Suche prüft standardisierte lokale Endpunkte für RCT, SUN2000, EMMA und direkte Wallboxen. Eine Fortschrittsanzeige pro geprüftem Adressblock könnte die Wartezeit besser erklären.
4. **Historie klar erklären:** Das aktuelle Archiv protokolliert nur Abfragen im Vordergrund. Für eine vollständige Tageskurve braucht es den noch offenen Geräte-Logger-Import oder eine ausdrücklich geplante Hintergrundlösung. Aus Lücken keine Ertragswerte berechnen.
5. **Updates reproduzierbar signieren:** Der Release-Build verwendet derzeit den lokalen Debug-Schlüssel. Für verlässlich installierbare Updates einen eigenen Release-Schlüssel sicher außerhalb des Repositorys verwalten. Bei geändertem Schlüssel lässt sich eine bereits installierte App möglicherweise nicht direkt aktualisieren; vorher eine Sicherung exportieren.
6. **Wallboxverlauf separat planen:** Die neue Wallboxverbindung speichert die Konfiguration, aber keine Messzeitreihe. Für Ladehistorie sind ein eigenes Geräte-/Messmodell und ein Migrationskonzept sinnvoll. Start/Stopp und Stromlimits benötigen eine separate, ausdrücklich gewünschte Erweiterung der Monitoring-Spezifikation.

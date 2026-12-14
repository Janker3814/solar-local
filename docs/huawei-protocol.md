# Huawei-Anbindung (experimentell)

## Umfang und Einrichtung

Der SUN2000-Adapter liest lokal über Modbus TCP. Hersteller, Port und Geräteadresse werden pro Profil gespeichert und mit Gerätesicherungen exportiert. Alte RCT-Profile bleiben lesbar; nach einer erfolgreichen Änderung wird der vollständige Profilstand atomar unter `inverterProfilesV2` gespeichert. Der alte Schlüssel bleibt zur Datenbewahrung bestehen und wird danach nicht mehr verwendet. Ein Downgrade übernimmt neue Profile nicht.

Huawei wird per lokaler IP eingerichtet. Bei freigegebenem Modbus TCP erlaubt **Direkt am Wechselrichter** die Angabe von Port und Unit-ID (0–247; bei Dongles die Adresse des Wechselrichters). **Über Huawei EMMA** verwendet den Anlagen-Endpunkt auf Unit-ID 0 und normalerweise Port 502. **Automatisch** beginnt mit dem gewählten Wechselrichter und prüft beim beobachteten Gateway-Fehler am Zähler auf EMMA. Die Verbindungsart wird pro Profil gespeichert. Die Verbindung verwendet Modbus TCP ohne TLS.

## EMMA-Anlagenwerte

Die App liest Anlagenwerte per FC03 und fragt die Geräteliste mit FC2B/0E ab. Sie übernimmt aktuelle PV-, Haus-, Netz- und Speicherleistung (30354–30361), bevorzugt die Netzleistung des eingebauten Zählers (31657), verwendet positiven Netzbezug und rechnet die Batterieleistung auf positive Entladung um. Für Tages- und Gesamtenergien verwendet sie die PV-, AC-, Netz-, Speicher- und Verbrauchszähler von EMMA. Ein gemeldeter Haus-Gesamtwert unter dem Tageswert bleibt als Rohwert in den technischen Details gekennzeichnet. Bei expliziter EMMA-Verbindung liest die App die Leistungen und Tageserträge der erkannten SUN2000 zusätzlich einzeln.

Für in der Geräteliste erkannte Huawei SCharger und Anschlüsse verwendet die App die gemeldeten Unit-IDs. Sie liest Spannung, Strom, Ladeleistung, Status, Energie und Temperatur, soweit die Geräte diese Werte bereitstellen. Eine manuell eingerichtete Wallbox hat Vorrang.

## SUN2000-Abfragen

Es werden ausschließlich feste FC03-Leseabfragen gesendet. Big Endian für Register und 32-Bit-Werte. Die Pflichtwerte sind Modell (30000, 15 Register), Seriennummer (30015, 10) und AC-Leistung (32080, 2). Der Modellname muss mit SUN2000 beginnen. Weitere Werte sind optional:

| Adresse | Wert | Umrechnung in der App |
| --- | --- | --- |
| 32064 | PV-Eingangsleistung, I32 | W |
| 32114 / 32106 | Tages-/Gesamtertrag, U32 | Rohwert × 10 Wh |
| 32087 | Temperatur, I16 | Rohwert / 10 °C |
| 32085 | Frequenz, U16 | Rohwert / 100 Hz |
| 37100 / 37113 | Zählerstatus / Netzleistung, I32 | Nur bei Status 1; Netzleistung negieren |
| 37762 / 37765 | Speicherstatus / Speicherleistung, I32 | Nur bei Status 1–4; Leistung negieren |
| 37760 | Speicher-SOC, U16 | Rohwert / 1000; außerhalb 0–1 unbekannt |

Die App verwendet Netzbezug positiv, Batterieentladung positiv. Hausleistung ist AC-Leistung plus Netzbezug. Batterieleistung darf nicht erneut addiert werden. Ohne online gemeldeten Netzzähler bleibt Hausleistung unbekannt. Die AC-Energie wird als AC-Ertrag bezeichnet und nicht als PV-DC-Ertrag ausgegeben. Speicheranzahl und Kapazität in Ah werden nicht aus Status oder kWh geschätzt.

U16/U32-All-One-Werte und die I16/I32-Grenzmarkierungen bleiben unbekannt. Ein gemessener Nullwert bleibt Null. Eine explizite Modbus-Ausnahme 02 für ein optionales Register bedeutet nicht verfügbar. Beim Zählerstatus über EMMA bedeutet die beobachtete Ausnahme 03 ebenfalls nicht verfügbar. Timeout, Verbindungsende, ungültige Frames und andere Modbus-Ausnahmen verwerfen den gesamten Abruf. Bereits angezeigte/archivierte Werte bleiben erhalten. Antworten werden auf Transaktions-ID, Protokoll-ID, Unit-ID, Funktionscode, Frame- und Nutzdatenlänge geprüft; fragmentierte TCP-Antworten werden zusammengesetzt.

## Wallbox

`readHuaweiWallbox` implementiert ausschließlich die **direkte Northbound-Modbus-TCP-Schnittstelle V1.0**. Für Anlagen mit EMMA gibt es den separaten Anlagenzugang oben. Eine feste FC03-Abfrage liest 14 Register ab `0x1000`: drei Spannungen (U32 / 10 V), drei Ströme (U32 / 10 A), Ausgangsleistung (U32 × 100 W). Geräteadresse standardmäßig 0, alternativ gemäß Gerätekonfiguration 0–247 oder 255. Der Port ist konfigurierbar.

Die Messregister enthalten keine Modell-/Seriennummer und keinen verlässlichen Stecker- oder Fahrzeugstatus. Die App zeigt daher die manuell gewählte Verbindung und den aus Ausgangsleistung abgeleiteten Ladehinweis; keine vorgetäuschte Geräteidentifikation, keinen Fahrzeug-SOC. Werte außerhalb plausibler Grenzen (800 V, 100 A, 22 kW) bleiben unbekannt. Eine vollständig unbrauchbare Antwort wird verworfen. Einstellungen werden erst nach erfolgreichem Lesen gespeichert. Fehlgeschlagene Abrufe behalten Werte mit Zeitstempel und Fehlerhinweis. Die Wallbox wird separat vom Wechselrichter und nur im App-Vordergrund abgefragt; ihre Leistung wird dem Hausverbrauch nicht noch einmal zugeschlagen. Ein Verlauf der Wallbox ist noch nicht implementiert.

## Quellen und Lizenz

Eigenständige Dart-Implementierung, kein Quelltext aus den Referenzprojekten übernommen. Die PDFs werden nicht mitgeliefert. Registerzahlen und Einheiten wurden mit folgenden öffentlichen Referenzen abgeglichen:

- Huawei, [Solar Inverter Modbus Interface Definitions, Issue 04, 2023-01-10](https://studylib.net/doc/28074698/solar-inverter-modbus-interface-definitions), insbesondere Speicher und Zähler.
- Huawei, [Solar Inverter Modbus Interface Definitions V3.0, 2023-01-17](https://device.report/m/9adddd8e6019913ec3922e456e2c96bcb502b2479e0c4722b2b58775b922430d.pdf), AC-Messwerte und Protokollrahmen.
- [huawei-solar-lib Registerreferenz](https://github.com/wlcrs/huawei-solar-lib/blob/2c5162f718dbf76ed8867e80e38243a23272b9eb/src/huawei_solar/registers.py) (GPL-3.0; nur als Referenz gelesen, kein Code übernommen).
- Huawei, [Northbound Modbus-TCP Interconnection Protocol for AC Chargers, V1.0, 2023-08-04](https://github.com/user-attachments/files/30915349/Northbound.Modbus-TCP.Interconnection.Protocol.for.AC.Chargers.pdf), Abschnitte 1.2 und 4.4.1.
- Huawei, [SmartHEMS V100R024C00 Modbus Interface Definitions](https://devicelib.my-gekko.com/download_docu.php?ext=pdf&fname=SmartHEMS+V100R024C00+MODBUS+Interface+Definitions.pdf&id_pk=280), Anlagenwerte und Geräteliste.
- [Verbindungsvarianten des Huawei-Solar-Projekts](https://github.com/wlcrs/huawei_solar/wiki/Connecting-to-the-inverter).

## Nachweis und Grenzen

Die Tests verwenden ausschließlich synthetische TCP-Antworten. Sie belegen Parsing, Skalierung, Vorzeichen, Fehlerverhalten und Profilspeicherung. **Anlagenwerte, beide SUN2000 und SCharger wurden über EMMA-A02 (SmartHEMS V100R025C00SPC142) auf echter Hardware ausgelesen.** Für die direkt angebundene Wallbox steht der Hardwareabruf noch aus. Eine gefundene Routerbezeichnung allein belegt weder Erreichbarkeit noch Firmware- oder Protokollkompatibilität. Insbesondere die tatsächliche Verfügbarkeit der direkten Northbound-Schnittstelle des SCharger ist offen; keine pauschale Zusage für SCharger-Firmware. Es werden keine Firmware-, Betriebs- oder Netzwerkeinstellungen verändert und keine Ladevorgänge gesteuert.

Erster Hardware-Abnahmetest: explizit gewähltes eigenes Gerät, Modell und Firmware lokal notieren, genau einen Abruf starten und PV/AC, Netzrichtung, Batterierichtung, SOC sowie Wallboxleistung mit Herstelleranzeige vergleichen. Gerätenamen, Adressen, Seriennummern und Messdaten nicht ins Repository übernehmen.

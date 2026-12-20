# Android-Hintergrundmessung

Wer den Tagesverlauf einer eingerichteten Anlage am Abend öffnet, kann auch Messwerte aus Zeiten sehen, in denen die App nicht im Vordergrund war.

## Abnahme

- Android plant etwa alle 15 Minuten eine Messung des aktiven Profils ein. Die tatsächliche Ausführungszeit hängt von Android ab. Die Hintergrundmessung lässt sich in den Einstellungen abschalten.
- Ohne WLAN im passenden privaten IPv4-/24-Netz oder bei aktivem VPN überspringt der Hintergrundjob den Lauf. Pro Lauf fragt er höchstens einmal die gespeicherte Adresse ab. Ist sie nicht erreichbar, wartet er bis zum nächsten Lauf. Die Vordergrund-App kann weiterhin ihre Wiederverbindung nutzen.
- Ein Hintergrundlauf überspringt einen gerade laufenden Abruf oder eine hinreichend aktuelle Messung. Die App speichert nur erfolgreiche Messwerte mit passender Gerätekennung. Ausgefallene Zeiten bleiben als Lücken im Verlauf sichtbar. Der Geräte-Logger wird dafür nicht abgefragt.

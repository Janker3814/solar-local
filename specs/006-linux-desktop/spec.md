# Solaranlage für Linux

Ein portables x86-64-Paket für CachyOS enthält den nativen Desktop-Runner, die Bibliotheken und die Anwendungsdaten. Die App verwendet dieselben lokalen Protokolle und dasselbe Sicherungsformat wie die Android- und Windows-Ausgaben. Verlauf und Einstellungen werden unter dem XDG-Datenverzeichnis gespeichert.

## Abnahme

- Das vollständig entpackte Release-Paket startet auf CachyOS mit GTK 3.
- Das kompilierte Programm liest über ein temporäres EMMA-Profil die Gesamtwerte sowie Werte zweier Wechselrichter und einer Wallbox von einer lokalen Simulation. Das Archiv enthält die erwarteten Werte.
- Nach einem Prozessneustart liest die App das gespeicherte Profil und archiviert eine neue Messung.
- Der E2E-Test verwendet ein temporäres XDG-Datenverzeichnis und schließt seine Prozesse nach dem Lauf.

# Entscheidungen

## 24.12.2026: Bilder für die HIG-Prüfung entstehen in GitHub Actions

Der Zweig `brain/hig-audit-claudewatch` enthält nur Belege: `.github/workflows/hig-capture.yml`
und `Scripts/hig-capture.sh` nehmen die echte App in hell und dunkel auf (leer, voll, Fehler).
Er wird nicht nach `main` gemergt.

Grund: Die vorhandenen Bilder zeigen nur den hellen, vollen Zustand, und am Mac sind Build und
Simulator für diese Prüfung ausgeschlossen. Kein Produktcode geändert.

# Form

Eigene iOS-App, die Whoop, Strava, Runna und MyFitnessPal ersetzt. Alle Messwerte kommen von der Apple Watch über Apple Health, alles bleibt auf dem iPhone.

## Aufbau der Oberfläche

Vier Tabs, helles Apple-Design (Systemfarben, eine Akzentfarbe, gruppierte Listen). Dunkel oder automatisch lässt sich im Profil einstellen.

| Tab | Beantwortet | Auf dem Bildschirm |
|---|---|---|
| Heute | Wie geht es mir, was steht an? | ein Satz als Schluss, drei Ringe, eine Liste für den Tag, die wichtigste Erkenntnis |
| Training | Was trainiere ich wann? | Wochenleiste, Einheiten des gewählten Tages, Laufplan, Kraft, Mobility, Verlauf |
| Ernährung | Was fehlt noch? | Ring mit Restkalorien, drei Makros, vier Mahlzeiten, Wasser, Gewicht |
| Körper | Wie entwickelt sich mein Körper? | je Bereich eine Karte mit Zahl und kleinem Diagramm |

Seltenes (Einstellungen, Bericht, Export, Backup, Widgets) liegt im Profil oben rechts auf Heute. Erklärungen stehen hinter dem kleinen i.

## Funktionen

**Eigene Schlüsse**
- Satz des Tages aus Erholung, Vitalwerten, Plan, Schlafschuld und Verletzung
- Regeln aus Studien, zum Beispiel wie stark ein langer Lauf wachsen darf
- Persönliche Muster aus den eigenen Daten, nur wenn sie statistisch standhalten
- Echter Energieverbrauch aus Essen und Waage
- Jede Erkenntnis nennt Sicherheit, Rechenweg und Quelle ([Details](docs/WISSENSCHAFT.md#14-eigene-schlüsse-erkenntnisse))

**Schlaf**
- Phasen (Tief, Kern, REM, Wach), Effizienz, Puls und Nachtwerte, Schlaf-Score
- Schlafbedarf für heute Nacht aus Grundbedarf, Belastung und Schlafschuld, empfohlene Schlafenszeit mit Erinnerung
- Regelmäßigkeit über die Woche

**Training**
- *Plan*: Trainingsplan aus Ziel, Datum und Zielzeit (5 km bis Ultra). Phasen, Wochenumfang, Paces nach Daniels-Form-Wert. Passt sich täglich an: erledigte und verpasste Läufe, Leistung (Paces werden schneller oder langsamer), Erholung (harte Einheit wird getauscht oder entschärft), Verletzung und Krankheit. Einheiten mit Intervallen und Pace-Warnungen gehen per WorkoutKit an die Trainings-App der Watch.
- *Laufplan-Vorlagen*: 0 auf 5 km (Gehen und Laufen im Wechsel, 8 Wochen), 5 km schneller, 10 km, Halbmarathon, Marathon
- *Kraftprogramme*: Einsteiger Ganzkörper, Zuhause mit Kurzhanteln, Beine & Po, Oberkörper/Unterkörper, Push/Pull/Beine, Läufer-Kraft, Kraft kompakt. Mit einem Tipp übernehmen.
- *Kraft*: Trainingsmodus mit einer Übung pro Bildschirm: Gewicht und Wiederholungen einstellen, Satz abhaken, Pause läuft, die App springt zur nächsten Übung. Vorschlag nach doppelter Progression, Satzpause mit Live Activity und Dynamic Island, Bestwerte, Verlauf pro Übung, Speichern in Apple Health
- *Aktivitäten*: alle Workouts, automatisch als Ausdauer oder Kraft erkannt. Lauf-Detail wie bei Strava: Route auf der Karte, Splits, Höhenprofil, Herzfrequenz-Zonen, Laufdynamik

**Verletzung und Krankheit**
- Körperstelle, Seite und Stärke angeben: Kraftübungen, die die Stelle belasten, werden automatisch ersetzt
- Lauf-Verletzung: Laufen wird zu lockerem Laufen oder Alternativtraining
- Krankheit: Training pausiert, danach sanfter Wiedereinstieg

**Ernährung**
- Kalorienziel aus Grundumsatz, aktiver Energie der Watch, geplantem Lauf und Ziel (Abnehmen, Halten, Aufbau)
- Barcode-Scanner und Suche über Open Food Facts, Grundnahrungsmittel, eigene Lebensmittel, zuletzt gegessen, Mahlzeit von gestern übernehmen
- Wochenübersicht

**Gesundheit (alle Whoop-Funktionen, mit Apple-Watch-Daten)**
- Erholung aus RMSSD (aus den Schlag-zu-Schlag-Daten der Nacht), Ruhepuls, Schlaf, Atemfrequenz und Temperatur
- HRV-Trend: 7-Tage-Schnitt gegen persönlichen Normalbereich, steuert den Trainingsplan (HRV-gesteuertes Training)
- Belastung 0–21 aus dem Puls über den ganzen Tag (Banister-TRIMP) plus muskulärer Last aus dem Krafttraining
- Schlafregelmäßigkeit als Sleep Regularity Index
- Stress-Monitor 0–3 und Atemübungen (zyklisches Seufzen, Resonanzatmung, Box-Atmung)
- Gesundheitsmonitor: 5 Nachtwerte gegen deinen Bereich, Frühwarnung bei Infekten
- Form-Alter und Tempo des Alterns aus 9 Faktoren mit Hazard Ratios aus großen Studien
- Journal mit Auswertung, welches Verhalten deine Erholung verändert
- Wochenziele für Aktivität, Kraft, Schritte und Schlaf
- Jeder Messwert hat eine Detailseite: 7 Tage bis 1 Jahr, Diagramm zum Antippen, Schnitt, Höchst- und Tiefstwert, Trend, Wochentags-Muster, Erklärung und Tipps
- Tagesansicht für jeden Tag: woraus sich die Erholung zusammensetzt, Vitalwerte gegen deinen Schnitt, Schlaf, Belastung, Workouts, Essen, Journal

**Schlafplan (wie Rise)**
- Jeden Tag ideale Schlafens- und Weckzeit: Weckzeit aus erstem Kalendertermin, festen Weckzeiten oder Gewohnheit, Schlafenszeit aus Bedarf, Einschlafdauer und Schlaffenster der inneren Uhr
- Echter Wecker per AlarmKit (iOS 26), auf Wunsch automatisch jeden Abend
- Energiekurve des Tages (Zwei-Prozess-Modell) mit Morgenhoch, Nachmittagstief, Abendhoch
- Tagesplan mit Erinnerungen: Tageslicht, letzter Kaffee, Nickerchen, Ende harter Einheiten, letzte Mahlzeit, Runterfahren
- Schlafschuld über 14 Nächte, Chronotyp

**KI-Coach**
- Chat über die Claude API mit all deinen Daten als Kontext, Tagesbriefing, Gedächtnis
- Läuft über einen eigenen Cloudflare Worker, der API-Schlüssel kommt nie aufs iPhone ([Einrichtung](docs/KI-COACH.md))

Formeln, Studien und Grenzen: [docs/WISSENSCHAFT.md](docs/WISSENSCHAFT.md)

**Widgets**
- Erholung (klein, Sperrbildschirm rund, rechteckig, Zeile), Heute (mittel), Trainingswoche (groß)
- Satzpause als Live Activity im Dynamic Island mit +30 s und Überspringen

### Außerdem
- **Zyklus**: Phase aus Apple Health, Prognose, Erholung und Gesundheitsmonitor um den Lutealphasen-Effekt bereinigt, Plan entschärft vor der Periode, Coach kennt die Phase
- **iCloud-Backup**: jede Änderung landet in iCloud Drive, neues iPhone übernimmt die Daten automatisch
- **Wochen-, Monats- und Jahresbericht** mit Highlights, Belastung-gegen-Erholung, Schlafkonsistenz, Push montags
- **Erinnerungen**: Morgenbriefing, Journal, Essen, Trinken
- **Ernährung**: Wasser, Gewicht (auch nach Health), Rezepte, gespeicherte Mahlzeiten, Favoriten, Schnell-Eintrag, 30/90-Tage-Verlauf
- **Laufen**: Bestzeiten, RPE nach jeder Einheit, Schuh-Kilometer mit Warnung, Wettkampftag mit Zwischenzeiten und Pacing für die Watch, Steigerungen, Laufband-Modus, Plan pausieren
- **Kraft**: Supersätze, Notizen pro Übung, Satzpause nach Übungstyp, Sätze pro Muskelgruppe pro Woche, RPE
- **Mobility**: 6 Routinen mit Timer, Empfehlung passend zur Verletzung
- **Siri**: "Wie ist meine Erholung in Form", Schlafenszeit, Wasser und Gewicht eintragen, Training starten, Briefing
- **Export**: CSV für Tageswerte, Kraft, Workouts, Ernährung; PDF-Gesundheitsbericht; JSON-Backup

### Mehrere Nutzer
- Jede Person installiert die App über TestFlight auf ihrem eigenen iPhone. Die Daten bleiben auf dem jeweiligen Gerät.
- Beim ersten Start fragt die App Name, Körperdaten und Ziel ab.

## Aufbau
- `Form/` App (SwiftUI, iOS 17)
- `FormWidgets/` Widget-Erweiterung mit Live Activity
- `FormTests/` Tests für Datenformat, Statistik und Trainingsablauf
- `Shared/` Code, den App und Widgets teilen (Farben, Widget-Daten, Live-Activity-Typen)
- `coach-worker/` Cloudflare Worker für den KI-Coach
- Daten liegen als JSON in der App Group `group.de.nicosellmaier.form`

## Build
Das Xcode-Projekt wird mit [XcodeGen](https://github.com/yonaskolb/XcodeGen) aus `project.yml` erzeugt.

- `build.yml`: baut bei jedem Push unsigniert
- `tests.yml`: führt die Tests im Simulator aus
- `screenshots.yml`: Screenshots im Simulator mit Beispieldaten (Commit-Nachricht mit `[shots]` oder manuell)
- `release.yml`: signiert und lädt zu TestFlight hoch, Einrichtung in [docs/TESTFLIGHT.md](docs/TESTFLIGHT.md)

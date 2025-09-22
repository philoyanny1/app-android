#if canImport(SwiftUI)
//
//  SpecialFeature.swift
//  BibelApp
//
//  Created by Philobatir Yanny on 31.07.25.
//


// DATEI: SpecialFeaturesListView.swift
// Diese neue Ansicht listet alle verfügbaren Zusatzfunktionen auf.

import SwiftUI

// Ein kleines Modell, um unsere Funktionen sauber zu definieren.
// Das macht den Code lesbarer und einfacher zu erweitern.
struct SpecialFeature: Identifiable {
    let id: String // Muss mit dem Dokument-Namen in Firestore übereinstimmen (z.B. "readersGroup")
    let name: String // Der Anzeigename für die Liste (z.B. "Lesungen")
    let description: String // Eine kurze Beschreibung
    let icon: String // Das Symbol für die Liste
    let iconColor: Color // Die Farbe des Symbols
}

struct SpecialFeaturesListView: View {

    // =========================================================================
    // HIER IST DEINE ZENTRALE LISTE ALLER FUNKTIONEN.
    // Wenn du eine neue Funktion hinzufügst, musst du sie nur hier eintragen.
    // =========================================================================
    let availableFeatures: [SpecialFeature] = [
        SpecialFeature(id: "readersGroup", name: "Lesungen", description: "Zugriff auf die Lesungs-Funktion", icon: "book.fill", iconColor: .brown),
        // Füge hier einfach neue Funktionen hinzu, z.B.:
        // SpecialFeature(id: "eventPlanners", name: "Event-Planer", description: "Kann Events erstellen", icon: "calendar.badge.plus", iconColor: .purple)
    ]

    var body: some View {
        // Wir verwenden hier direkt den Inhalt der Liste, da sie innerhalb
        // eines NavigationStacks in der SuperAdminView angezeigt wird.
        List {
            Section(header: Text("Funktionen verwalten")) {
                ForEach(availableFeatures) { feature in
                    // Dieser Link führt zur bekannten FeatureManagementView und übergibt
                    // den Namen der Funktion (id) und den Anzeigenamen (name).
                    NavigationLink(destination: FeatureManagementView(featureName: feature.id, title: feature.name)) {
                        // Wir verwenden die bekannte SettingsRow für ein konsistentes Design
                        SettingsRow(
                            title: feature.name,
                            subtitle: feature.description,
                            icon: feature.icon,
                            iconColor: feature.iconColor
                        )
                    }
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationTitle("Zusatzfunktionen")
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif

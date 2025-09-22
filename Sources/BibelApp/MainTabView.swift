#if canImport(SwiftUI)
// DATEI: MainTabView.swift

import SwiftUI
import FirebaseAuth
import UIKit

struct MainTabView: View {
    @State private var selectedClassItem: ClassInfo? = nil
    @EnvironmentObject var userSession: UserSession

    @State private var selectedTab: Int = 0
    @State private var barHeight: CGFloat = 64            // wird gemessen
    @State private var isKeyboardVisible: Bool = false    // <<< NEU
    private let barVerticalOffset: CGFloat = 20           // ganz wenig weiter unten (positiv = tiefer)
    private let bottomBuffer: CGFloat = 12                // kleiner Puffer für bessere Erreichbarkeit
    let userRole: String
    let onLogout: () -> Void

    init(userRole: String, onLogout: @escaping () -> Void) {
        self.userRole = userRole
        self.onLogout = onLogout
        UITabBar.appearance().isHidden = true
    }

    private struct TabSpec: Identifiable {
        let id: Int
        let title: String
        let systemImage: String
        let content: AnyView
    }

    private var tabs: [TabSpec] {
        var idx = 0
        var result: [TabSpec] = []

        if userRole == "admin" || userRole == "teacher" {
            result.append(.init(
                id: idx, title: "Dashboard", systemImage: "house.fill",
                content: AnyView(TeacherDashboardView(selectedClassItem: $selectedClassItem, onLogout: onLogout)
                    .environmentObject(userSession))
            ))
            idx += 1
        }

        if userRole == "admin" && userSession.isSchoolAdmin {
            result.append(.init(
                id: idx, title: "Admin", systemImage: "shield.fill",
                content: AnyView(AdminView(onLogout: onLogout).environmentObject(userSession))
            ))
            idx += 1
        }

        if userRole == "student" || userSession.hasStudentRole {
            result.append(.init(
                id: idx, title: "Klassen", systemImage: "books.vertical.fill",
                content: AnyView(StudentDashboardView().environmentObject(userSession))
            ))
            idx += 1
        }

        if userSession.hasReadersGroupAccess {
            result.append(.init(
                id: idx, title: "Lesungen", systemImage: "book.fill",
                content: AnyView(ChurchReadingAppView().environmentObject(userSession))
            ))
            idx += 1
        }

        return result
    }

    private var shouldShowTabBar: Bool { tabs.count > 1 }
    private var contentInset: CGFloat {
        isKeyboardVisible ? 0 : (barHeight + barVerticalOffset + bottomBuffer)
    }

    var body: some View {
        ZStack {
            LinearGradient(
                gradient: Gradient(colors: [Color.white, Color(hex: "F5F5F5")]),
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            if shouldShowTabBar {
                TabView(selection: $selectedTab) {
                    ForEach(tabs) { t in
                        t.content
                            .tag(t.id)
                            // echter Safe-Area-Inset unten – fällt bei Tastatur weg
                            #if !SKIP
                            .safeAreaInset(edge: .bottom) {
                                Color.clear.frame(height: contentInset)
                            }
                            #else
                            .padding(.bottom, contentInset)
                            #endif
                    }
                }
                .environment(\.horizontalSizeClass, .compact)
                .toolbar(.hidden, for: .tabBar)
            } else {
                let view = singleTabContent
                #if !SKIP
                view
                    .safeAreaInset(edge: .bottom) {
                        Color.clear.frame(height: contentInset)
                    }
                #else
                view
                    .padding(.bottom, contentInset)
                #endif
            }
        }
        // Bar NICHT mehr per .safeAreaInset einfügen, sondern als fixes Overlay
        .overlay(alignment: .bottom) {
            if shouldShowTabBar {
                CustomGlassTabBar(
                    selectedTab: $selectedTab,
                    items: tabs.map { ($0.id, $0.title, $0.systemImage) }
                )
                .offset(y: barVerticalOffset)
                #if !SKIP
                .ignoresSafeArea(.keyboard, edges: .bottom)   // iOS
                #endif
                .background(
                    GeometryReader { geo in
                        Color.clear.preference(key: BarHeightKey.self, value: geo.size.height)
                    }
                )
            }
        }
        .onPreferenceChange(BarHeightKey.self) { h in
            withAnimation(.easeInOut(duration: 0.15)) { barHeight = h }
        }
        #if !SKIP
        .ignoresSafeArea(.keyboard)                            // iOS: gesamte View ignoriert Keyboard-Resizing
        #endif
        .onAppear {
            clampSelection()
        }
        // Tastatur-Status verfolgen
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isKeyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isKeyboardVisible = false
        }
        .onChange(of: tabs.count) { _ in clampSelection() }
        .tint(.brown)
    }

    private var singleTabContent: some View {
        Group {
            if let only = tabs.first {
                only.content
            } else {
                Text("Keine Inhalte verfügbar.")
                    .font(.title2)
                    .foregroundColor(.secondary)
            }
        }
    }

    private func clampSelection() {
        if tabs.isEmpty { selectedTab = 0; return }
        if !tabs.contains(where: { $0.id == selectedTab }) {
            selectedTab = tabs.first?.id ?? 0
        }
    }
}

// Höhe der Custom-Bar messen
fileprivate struct BarHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

// Glasige, stark verschwommene, runde TabBar (ohne Center-Button)
fileprivate struct CustomGlassTabBar: View {
    @Binding var selectedTab: Int
    let items: [(id: Int, title: String, systemImage: String)]

    private let corner: CGFloat = 28
    private let innerHPadding: CGFloat = 18
    private let outerHPadding: CGFloat = 12
    private let barBodyHeight: CGFloat = 64

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .stroke(Color.white.opacity(0.10), lineWidth: 0.5)
                )
                .shadow(color: Color.black.opacity(0.12), radius: 12, x: 0, y: 4)

            HStack(spacing: 0) {
                ForEach(items, id: \.id) { it in
                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                            selectedTab = it.id
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: it.systemImage)
                                .font(.system(size: 20, weight: selectedTab == it.id ? .semibold : .regular))
                                .opacity(selectedTab == it.id ? 1 : 0.75)
                            Text(it.title)
                                .font(.system(size: 12, weight: selectedTab == it.id ? .semibold : .regular))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(selectedTab == it.id ? Color.brown : Color.gray)
                        .padding(.vertical, 10)
                        #if !SKIP
                        .contentShape(Rectangle())
                        #endif
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, innerHPadding)
        }
        .frame(height: barBodyHeight)
        .padding(.horizontal, outerHPadding)
    }
}
#endif

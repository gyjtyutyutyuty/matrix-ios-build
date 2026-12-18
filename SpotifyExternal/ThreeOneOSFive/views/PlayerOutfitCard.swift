import SwiftUI
import UIKit
import Combine

/// Home card for the player-intel API. Looks up a numeric Free Fire UID,
/// keeps a small on-device roster and leaves the selected player's assembled
/// outfit to the rotating hero stage above.
struct PlayerOutfitLookupCard: View {
    /// Mirrors Home's download state so the outfit tile and its refresh button
    /// do not disagree with the hero stage above.
    var isOutfitLoading: Bool = false
    var outfitFailed: Bool = false
    /// Home drops the cached GLB and re-downloads the selected outfit.
    var onRefreshClothes: (() -> Void)? = nil

    @AppStorage(PlayerRosterStore.selectedUIDKey) private var lastUID = ""
    @AppStorage("spotify_intel_query_draft") private var query = ""
    @State private var roster: [PlayerIntelEntry] = PlayerRosterStore.load()
    @State private var isLookingUp = false
    @State private var isRefreshingClothes = false
    @State private var message: String?
    @FocusState private var queryFocused: Bool

    init(
        isOutfitLoading: Bool = false,
        outfitFailed: Bool = false,
        onRefreshClothes: (() -> Void)? = nil
    ) {
        self.isOutfitLoading = isOutfitLoading
        self.outfitFailed = outfitFailed
        self.onRefreshClothes = onRefreshClothes
    }

    private var selectedEntry: PlayerIntelEntry? {
        if !lastUID.isEmpty, let match = roster.first(where: { $0.uid == lastUID }) {
            return match
        }
        return roster.first
    }

    private var isBusy: Bool {
        isLookingUp || isRefreshingClothes
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                ExternalSectionLabel(text: "Player outfit", trailing: "Live 3D")
                if isLookingUp {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(AppPalette.brand)
                }
            }

            Text("Look up a Free Fire UID to fetch the public profile and rotate the assembled outfit on the hero stage. The roster stays on this iPhone.")
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(AppPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            searchBar

            if !roster.isEmpty {
                rosterRail
            }

            if let entry = selectedEntry {
                profileHeader(entry)
                outfitStatus(entry)
            }

            if let message {
                Text(message)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(AppPalette.amber)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Player lookup: \(message)")
            }
        }
        .padding(16)
        .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(AppPalette.hairline.opacity(0.8), lineWidth: 0.5)
        }
        .onAppear {
            roster = PlayerRosterStore.load()
            if lastUID.isEmpty, let first = roster.first {
                lastUID = first.uid
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .playerIntelRosterDidChange)) { _ in
            let stored = PlayerRosterStore.load()
            if stored != roster {
                roster = stored
            }
        }
    }

    // MARK: Search

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(AppPalette.textTertiary)

            TextField("Free Fire UID (5-15 digits)", text: $query)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(AppPalette.textPrimary)
                .keyboardType(.numberPad)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($queryFocused)
                .submitLabel(.search)
                .onSubmit(lookup)
                .accessibilityLabel("Free Fire UID")

            if !query.isEmpty {
                Button {
                    query = ""
                    message = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(AppPalette.textTertiary)
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear UID")
            }

            Button(action: lookup) {
                Text(isLookingUp ? "..." : "Look up")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 14)
                    .frame(minWidth: 76, minHeight: 34)
                    .background(AppPalette.brand, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .opacity(isBusy ? 0.65 : 1)
            .accessibilityLabel("Look up player")
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 48)
        .background(AppPalette.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    queryFocused ? AppPalette.brand.opacity(0.75) : AppPalette.hairline.opacity(0.9),
                    lineWidth: 1
                )
        }
    }

    // MARK: Roster

    private var rosterRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(roster) { entry in
                    let active = entry.uid == selectedEntry?.uid
                    Button {
                        AppHaptics.select()
                        lastUID = entry.uid
                        message = nil
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: active ? "person.fill" : "person")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(active ? AppPalette.brand : AppPalette.textTertiary)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(entry.profile?.nickname ?? "UID \(entry.uid)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(AppPalette.textPrimary)
                                    .lineLimit(1)
                                Text(entry.uid)
                                    .font(.system(size: 10, weight: .regular))
                                    .foregroundStyle(AppPalette.textTertiary)
                                    .monospacedDigit()
                            }
                        }
                        .padding(.horizontal, 10)
                        .frame(minHeight: 38)
                        .background(
                            active ? AppPalette.brand.opacity(0.14) : AppPalette.raised,
                            in: Capsule()
                        )
                        .overlay {
                            Capsule()
                                .strokeBorder(
                                    active ? AppPalette.brand.opacity(0.85) : AppPalette.hairline.opacity(0.8),
                                    lineWidth: 1
                                )
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy)
                    .accessibilityLabel("Select player \(entry.profile?.nickname ?? entry.uid)")
                    .accessibilityAddTraits(active ? AccessibilityTraits.isSelected : AccessibilityTraits())
                }
            }
        }
    }

    @ViewBuilder
    private func profileHeader(_ entry: PlayerIntelEntry) -> some View {
        let profile = entry.profile
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(profile?.nickname ?? "UID \(entry.uid)")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(AppPalette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                HStack(spacing: 6) {
                    Text("UID \(entry.uid)")
                        .monospacedDigit()
                    if let region = profile?.region, !region.isEmpty {
                        Text("·")
                        Text(region.uppercased())
                    }
                    if let level = profile?.level, level > 0 {
                        Text("·")
                        Text("Lv \(level)")
                    }
                    if let rank = profile?.rank, !rank.isEmpty {
                        Text("·")
                        Text(rank)
                    }
                }
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(AppPalette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }

            Spacer(minLength: 6)

            Button {
                refreshSelected()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppPalette.textPrimary)
                    .frame(width: 38, height: 38)
                    .background(AppPalette.raised, in: Circle())
                    .overlay(Circle().strokeBorder(AppPalette.hairline.opacity(0.9), lineWidth: 0.8))
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .opacity(isBusy ? 0.55 : 1)
            .accessibilityLabel("Refresh player profile")

            Button {
                removeSelected()
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppPalette.coral)
                    .frame(width: 38, height: 38)
                    .background(AppPalette.raised, in: Circle())
                    .overlay(Circle().strokeBorder(AppPalette.hairline.opacity(0.9), lineWidth: 0.8))
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .opacity(isBusy ? 0.55 : 1)
            .accessibilityLabel("Remove player from roster")
        }
    }

    // MARK: Outfit status

    @ViewBuilder
    private func outfitStatus(_ entry: PlayerIntelEntry) -> some View {
        let hasOutfit = entry.profile?.outfitURL != nil
        let statusColor = outfitStatusColor(hasOutfit: hasOutfit)
        let statusSymbol = outfitStatusSymbol(hasOutfit: hasOutfit)

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    Circle()
                        .fill(statusColor.opacity(0.14))
                    if isOutfitLoading {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(AppPalette.brand)
                    } else {
                        Image(systemName: statusSymbol)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(statusColor)
                    }
                }
                .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(outfitStatusTitle(entry, hasOutfit: hasOutfit))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AppPalette.textPrimary)
                    Text(outfitStatusDetail(entry, hasOutfit: hasOutfit))
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(AppPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            if hasOutfit {
                Button(action: refreshClothes) {
                    HStack(spacing: 6) {
                        if isRefreshingClothes || isOutfitLoading {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(AppPalette.brand)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        Text(refreshButtonTitle)
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(AppPalette.brand)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background(AppPalette.brand.opacity(0.10), in: Capsule())
                    .overlay {
                        Capsule()
                            .strokeBorder(AppPalette.brand.opacity(0.45), lineWidth: 0.8)
                    }
                }
                .buttonStyle(.plain)
                .disabled(isBusy || isOutfitLoading)
                .opacity(isBusy || isOutfitLoading ? 0.68 : 1)
                .accessibilityLabel("Refresh clothes")
                .accessibilityHint("Fetches the latest outfit and downloads it again for the 3D stage")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppPalette.raised.opacity(0.7), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var refreshButtonTitle: String {
        if isRefreshingClothes { return "Refreshing clothes" }
        if isOutfitLoading { return "Loading outfit" }
        return "Refresh clothes"
    }

    private func outfitStatusColor(hasOutfit: Bool) -> Color {
        if outfitFailed { return AppPalette.amber }
        if hasOutfit { return AppPalette.brand }
        return AppPalette.textTertiary
    }

    private func outfitStatusSymbol(hasOutfit: Bool) -> String {
        if outfitFailed { return "exclamationmark.triangle.fill" }
        return hasOutfit ? "cube.fill" : "cube.transparent"
    }

    private func outfitStatusTitle(_ entry: PlayerIntelEntry, hasOutfit: Bool) -> String {
        if entry.profile == nil { return "Profile needed" }
        if isOutfitLoading { return "Loading outfit" }
        if outfitFailed { return "Outfit didn't load" }
        return hasOutfit ? "Assembled outfit" : "No 3D outfit"
    }

    private func outfitStatusDetail(_ entry: PlayerIntelEntry, hasOutfit: Bool) -> String {
        if entry.profile == nil {
            return "Look up this UID again to load the profile and outfit."
        }
        if isOutfitLoading {
            return "Downloading the assembled 3D outfit for the hero stage."
        }
        if outfitFailed {
            return "The GLB could not be loaded. Refresh clothes to fetch a clean copy."
        }
        if hasOutfit {
            return "Drag the hero stage to rotate the player."
        }
        return "This player has no assembled 3D outfit. The bundled character stays on stage."
    }

    // MARK: Actions

    private func sanitizedUID(_ raw: String) -> String? {
        let uid = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (5...15).contains(uid.count), uid.allSatisfy(\.isNumber) else { return nil }
        return uid
    }

    private func lookup() {
        guard !isBusy else { return }
        guard let uid = sanitizedUID(query) else {
            message = "Enter a Free Fire UID with 5 to 15 digits."
            return
        }
        queryFocused = false
        message = nil
        isLookingUp = true

        Task { @MainActor in
            defer { isLookingUp = false }
            do {
                let snapshot = try await PlayerIntelService.shared.lookup(uid: uid)
                store(snapshot)
                query = ""
                message = nil
            } catch {
                message = describe(error)
            }
        }
    }

    private func refreshSelected() {
        guard !isBusy, let entry = selectedEntry else { return }
        message = nil
        isLookingUp = true

        Task { @MainActor in
            defer { isLookingUp = false }
            do {
                let snapshot = try await PlayerIntelService.shared.lookup(uid: entry.uid)
                store(snapshot)
                message = nil
            } catch {
                message = describe(error)
            }
        }
    }

    /// Re-reads the selected player's profile, then asks Home to drop the
    /// cached GLB and re-download the assembled outfit even when the URL is
    /// unchanged. A failed profile read still busts the cache so an offline
    /// edge hiccup never blocks a clean outfit reload.
    private func refreshClothes() {
        guard !isBusy, let entry = selectedEntry, entry.profile?.outfitURL != nil else { return }
        message = nil
        isRefreshingClothes = true

        Task { @MainActor in
            defer { isRefreshingClothes = false }
            do {
                let snapshot = try await PlayerIntelService.shared.lookup(uid: entry.uid)
                store(snapshot, keepingStats: entry.stats)
                onRefreshClothes?()
            } catch {
                message = describe(error)
                onRefreshClothes?()
            }
        }
    }

    private func removeSelected() {
        guard !isBusy, let entry = selectedEntry else { return }
        AppHaptics.select()
        roster.removeAll { $0.uid == entry.uid }
        PlayerRosterStore.save(roster)
        lastUID = roster.first?.uid ?? ""
        message = nil
    }

    /// Upserts a looked-up profile into the roster and selects it. The previous
    /// stats survive because the profile endpoint only returns the summary.
    @discardableResult
    private func store(
        _ snapshot: PlayerIntelSnapshot,
        keepingStats fallback: PlayerGameStats? = nil
    ) -> PlayerIntelEntry {
        let existing = roster.first(where: { $0.uid == snapshot.profile.uid })
        let entry = PlayerIntelEntry(
            uid: snapshot.profile.uid,
            profile: snapshot.profile,
            items: snapshot.items,
            stats: existing?.stats ?? fallback,
            outfitFailed: false,
            errorKey: nil,
            isLoading: false
        )
        if let index = roster.firstIndex(where: { $0.uid == entry.uid }) {
            roster[index] = entry
        } else {
            roster.insert(entry, at: 0)
        }
        PlayerRosterStore.save(roster)
        lastUID = entry.uid
        return entry
    }

    private func describe(_ error: Error) -> String {
        guard let intel = error as? PlayerIntelError else {
            return "The player lookup failed. Try again."
        }
        switch intel {
        case .invalidID:
            return "Enter a Free Fire UID with 5 to 15 digits."
        case .notFound:
            return "No Free Fire player was found for that UID."
        case .outfitUnavailable:
            return "That player has no outfit available."
        case .offline:
            return "No connection to the player-intel service."
        case .service:
            return "The player-intel service did not answer. Try again."
        }
    }
}

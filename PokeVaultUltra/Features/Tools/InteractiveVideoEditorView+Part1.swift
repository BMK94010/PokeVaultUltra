import SwiftUI
import AVFoundation
import PhotosUI
import Photos

extension InteractiveVideoEditorView {
    var tiktokShortsSafeZonesOverlay: some View {
        ZStack {
            // Right column: Like / Comment / Share dead zone
            HStack {
                Spacer()
                VStack(spacing: 14) {
                    Spacer()
                    ForEach(["heart.fill", "bubble.right.fill", "arrowshape.turn.up.right.fill"], id: \.self) { ic in
                        Image(systemName: ic)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(width: 30, height: 30)
                            .background(KardsTokens.loss.opacity(0.32), in: Circle())
                    }
                }
                .padding(.trailing, 10)
                .padding(.bottom, 84)
            }
            // Bottom caption dead zone
            VStack {
                Spacer()
                Rectangle()
                    .fill(KardsTokens.loss.opacity(0.24))
                    .frame(height: 76)
                    .overlay(
                        Text("ZONE DESCRIPTION TIKTOK / SHORTS")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.8))
                    )
            }
        }
        .allowsHitTesting(false)
    }

    var topToolbar: some View {
        HStack(spacing: 10) {
            Button {
                vm.cleanupObservers()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(KardsTokens.text)
                    .frame(width: 36, height: 36)
                    .background(KardsTokens.surfaceElevated, in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            }
            .accessibilityLabel("Fermer")

            Button {
                vm.showBoosterSettings = true
                Haptics.selection()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "shippingbox.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color(kardsHex: 0xE5C16E))
                    Text(vm.project.boostersCount > 1
                         ? "B\(vm.project.currentBoosterIndex)/\(vm.project.boostersCount) · \(vm.project.boosterTitle)"
                         : vm.project.boosterTitle)
                        .font(.system(size: 12, weight: .bold))
                        .lineLimit(1)
                    Text("· \(formatEUR(vm.project.totalBoosterCostEUR))")
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color(kardsHex: 0xE5C16E))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(KardsTokens.textSecondary)
                }
                .foregroundStyle(KardsTokens.text)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(KardsTokens.surfaceElevated, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            }

            Spacer()

            Button {
                KardsMotion.animate(KardsMotion.snappy) { vm.showSafeZone.toggle() }
                Haptics.selection()
            } label: {
                Image(systemName: vm.showSafeZone ? "viewfinder.circle.fill" : "viewfinder.circle")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(vm.showSafeZone ? Color(kardsHex: 0x6B93FF) : KardsTokens.textSecondary)
                    .frame(width: 36, height: 36)
                    .background(KardsTokens.surfaceElevated, in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            }
            .accessibilityLabel(vm.showSafeZone ? "Masquer les marges TikTok" : "Afficher les marges TikTok")

            Button {
                vm.showExportSheet = true
                Haptics.medium()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 12, weight: .bold))
                    Text("Exporter")
                        .font(.system(size: 12.5, weight: .bold))
                }
                .foregroundStyle(vm.videoURL == nil ? .white.opacity(0.5) : Color(kardsHex: 0x06080D))
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(
                    vm.videoURL == nil
                        ? AnyShapeStyle(KardsTokens.surfaceElevated)
                        : AnyShapeStyle(LinearGradient(colors: [Color(kardsHex: 0x2CE080), Color(kardsHex: 0x09B1BA)], startPoint: .topLeading, endPoint: .bottomTrailing)),
                    in: Capsule()
                )
            }
            .disabled(vm.videoURL == nil)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    // MARK: - 2. 9:16 Video Preview Stage with WYSIWYG Gauge & Central +XX € Animations

    var videoPreviewStage: some View {
        GeometryReader { geo in
            let availH = max(geo.size.height, 100)
            let availW = max(geo.size.width, 100)
            let stageW = min(availW, availH * (9.0 / 16.0))
            let stageH = stageW * (16.0 / 9.0)
            let snap = vm.currentSnapshot

            ZStack {
                PVInteractivePlayerLayerView(player: vm.player)
                    .frame(width: stageW, height: stageH)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        vm.togglePlayPause()
                    }

                // Hook Preview (0..2.6s)
                if vm.project.showHookOverlay && vm.currentTime <= 2.6 && !vm.project.hookText.isEmpty {
                    VStack {
                        HStack {
                            Text(vm.project.hookText)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .frame(maxWidth: stageW * 0.54, alignment: .leading)
                            Spacer()
                        }
                        .padding(.top, stageH * 0.065)
                        .padding(.leading, 8)
                        Spacer()
                    }
                    .frame(width: stageW, height: stageH)
                    .allowsHitTesting(false)
                }

                // Top-Right WYSIWYG Profitability Gauge HUD
                if vm.project.showGaugeOverlay {
                    VStack {
                        HStack {
                            Spacer()
                            wysiwygGaugeHUD(snapshot: snap, stageWidth: stageW)
                                .padding(.top, stageH * 0.065)
                                .padding(.trailing, 8)
                        }
                        Spacer()
                    }
                    .frame(width: stageW, height: stageH)
                    .allowsHitTesting(false)
                }

                // Center WYSIWYG +XX,XX € Animated Popups
                if vm.project.showCentralPopups {
                    ZStack {
                        ForEach(snap.activePopups) { event in
                            let elapsed = max(0, vm.currentTime - event.timestamp)
                            let slotY = InteractiveVideoTimelineProject.popupSlotOffsetY(
                                for: event,
                                in: vm.project.events,
                                step: 44
                            )
                            centralPopupPreview(event: event, elapsed: elapsed)
                                .offset(y: -slotY)
                        }
                    }
                    .frame(width: stageW, height: stageH)
                    .allowsHitTesting(false)
                }

                // Optional TikTok/Shorts Safe Zone Guide
                if vm.showSafeZone {
                    VStack(spacing: 0) {
                        Rectangle().fill(KardsTokens.loss.opacity(0.14)).frame(height: stageH * 0.065)
                        Spacer()
                        HStack {
                            Spacer()
                            Rectangle().fill(KardsTokens.loss.opacity(0.14)).frame(width: stageW * 0.16, height: stageH * 0.34)
                        }
                        Rectangle().fill(KardsTokens.loss.opacity(0.14)).frame(height: stageH * 0.19)
                    }
                    .frame(width: stageW, height: stageH)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .allowsHitTesting(false)
                }

                // Play indicator overlay when paused
                if !vm.isPlaying {
                    Image(systemName: "play.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(width: 56, height: 56)
                        .background(.ultraThinMaterial, in: Circle())
                        .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    func wysiwygGaugeHUD(snapshot: InteractiveGaugeSnapshot, stageWidth: CGFloat) -> some View {
        let hudW = max(116, stageWidth * 0.36)
        let barColor: Color = snapshot.isProfitable
            ? KardsTokens.gain
            : (snapshot.progressRatio >= 0.5 ? KardsTokens.warning : KardsTokens.loss)
        let theme = vm.project.hudTheme
        let bgFill: Color = switch theme {
        case .pokepoka: Color(red: 0.05, green: 0.06, blue: 0.11).opacity(0.88)
        case .goldVIP: Color(red: 0.11, green: 0.08, blue: 0.03).opacity(0.90)
        case .cyberNeon: Color(red: 0.04, green: 0.05, blue: 0.15).opacity(0.90)
        case .minimalApple: Color(red: 0.07, green: 0.08, blue: 0.10).opacity(0.84)
        }
        let borderColor: Color = snapshot.isProfitable
            ? KardsTokens.gain.opacity(0.8)
            : (theme == .goldVIP ? KardsTokens.warning.opacity(0.8)
               : (theme == .cyberNeon ? KardsTokens.info.opacity(0.8)
                  : (theme == .pokepoka ? KardsTokens.loss.opacity(0.65) : Color.white.opacity(0.18))))
        let headerTitle = (vm.project.boostersCount > 1
            ? "B\(vm.project.currentBoosterIndex)/\(vm.project.boostersCount) · "
            : "") + vm.project.boosterTitle

        return VStack(alignment: .leading, spacing: 4) {
            Text(headerTitle.uppercased())
                .font(.system(size: 7.2, weight: .black))
                .tracking(0.4)
                .foregroundStyle(theme == .goldVIP ? KardsTokens.warning : (theme == .cyberNeon ? KardsTokens.info : KardsTokens.textSecondary))
                .lineLimit(1)

            Text(formatEUR(snapshot.totalValueEUR))
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(snapshot.isProfitable ? KardsTokens.gain : .white)

            Text((snapshot.isProfitable ? "RENTABLE " : "Net ") + formatSignedEUR(snapshot.netResultEUR))
                .font(.system(size: 8.5, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(snapshot.isProfitable ? KardsTokens.gain : KardsTokens.loss)
                .lineLimit(1)

            GeometryReader { barGeo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.14))
                    Capsule()
                        .fill(barColor)
                        .frame(width: barGeo.size.width * CGFloat(snapshot.progressRatio))
                        .kardsAnimation(KardsMotion.expressive, value: snapshot.progressRatio)
                }
            }
            .frame(height: 6)

            if !snapshot.recentHits.isEmpty {
                VStack(alignment: .leading, spacing: 1.5) {
                    ForEach(snapshot.recentHits.prefix(3)) { hit in
                        Text("\(hit.formattedDelta) \(hit.cardName)")
                            .font(.system(size: 7.5, weight: .semibold))
                            .foregroundStyle(hit.tier == .maxiHit ? KardsTokens.warning : .white.opacity(0.85))
                            .lineLimit(1)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(8)
        .frame(width: hudW, alignment: .leading)
        .background(bgFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(borderColor, lineWidth: 1.2)
        )
    }

    func centralPopupPreview(event: TimedHitEvent, elapsed: Double) -> some View {
        let p = min(max(elapsed / event.popupDuration, 0), 1)
        let opacity: Double = p < 0.12 ? (p / 0.12) : (p > 0.78 ? max(0, (1.0 - p) / 0.22) : 1.0)
        let scale: CGFloat = p < 0.14 ? (0.45 + CGFloat(p / 0.14) * 0.72) : (p < 0.28 ? (1.17 - CGFloat((p - 0.14) / 0.14) * 0.17) : 1.0)
        let riseY: CGFloat = -CGFloat(p) * 26

        let tier = event.tier
        return ZStack {
            if tier == .bigHit || tier == .maxiHit {
                Circle()
                    .stroke(tier == .maxiHit ? KardsTokens.warning : KardsTokens.warning, lineWidth: tier == .maxiHit ? 3 : 2)
                    .frame(width: 96, height: 96)
                    .scaleEffect(0.6 + CGFloat(min(p * 2.4, 1.5)))
                    .opacity(max(0, 0.85 - p * 1.9))
            }

            VStack(spacing: 2) {
                if tier != .normal {
                    Text(tier == .maxiHit ? "✦ MAXI HIT ✦" : "★ GROS HIT ★")
                        .font(.system(size: 9, weight: .black))
                        .tracking(1.2)
                        .foregroundStyle(Color(red: 0.99, green: 0.92, blue: 0.54))
                }
                Text(event.formattedDelta)
                    .font(.system(size: tier == .maxiHit ? 30 : (tier == .bigHit ? 26 : 22), weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(tier == .normal ? KardsTokens.gain : .white)
                if !event.cardName.isEmpty {
                    Text(event.cardName)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, tier == .maxiHit ? 22 : 16)
            .padding(.vertical, tier == .normal ? 9 : 12)
            .background {
                if tier == .maxiHit {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(KardsTokens.accent())
                } else if tier == .bigHit {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.20, green: 0.14, blue: 0.03), Color(red: 0.36, green: 0.24, blue: 0.05)], startPoint: .topLeading, endPoint: .bottomTrailing))
                } else {
                    Capsule()
                        .fill(Color(red: 0.05, green: 0.07, blue: 0.12).opacity(0.92))
                }
            }
            .overlay {
                if tier == .normal {
                    Capsule().strokeBorder(KardsTokens.gain.opacity(0.9), lineWidth: 1.5)
                } else {
                    RoundedRectangle(cornerRadius: tier == .maxiHit ? 16 : 15, style: .continuous)
                        .strokeBorder(KardsTokens.warning, lineWidth: tier == .maxiHit ? 2.2 : 1.8)
                }
            }
            .shadow(color: (tier == .normal ? KardsTokens.gain : KardsTokens.warning).opacity(0.55), radius: 14)
        }
        .scaleEffect(scale)
        .offset(y: riseY)
        .opacity(opacity)
    }

    // MARK: - 3. Bottom Interactive Timeline & Gauge Buttons Dock
}

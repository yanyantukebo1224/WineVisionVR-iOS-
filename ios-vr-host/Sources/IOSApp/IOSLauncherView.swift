import SwiftUI
import UniformTypeIdentifiers
import WindowsVRCore

@MainActor
struct IOSLauncherView: View {
    @State private var model = LauncherModel()
    @StateObject private var host = IOSVRHostController()
    @State private var importingManifest = false
    @State private var importingGameFolder = false
    @State private var isShowingHostDetails = false
    @State private var selectedSection = 0

    private let accent = Color(red: 0.40, green: 0.72, blue: 1.0)

    var body: some View {
        ZStack {
            background
            IOSVRHostView(controller: host).opacity(model.hasAcceptedLaunch ? 1 : 0)
            if model.hasAcceptedLaunch {
                activeSession
            } else {
                launcher
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            host.start()
            model.refreshTransferredGames()
        }
        .fileImporter(
            isPresented: $importingManifest,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false,
            onCompletion: model.importManifest
        )
        .fileImporter(
            isPresented: $importingGameFolder,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false,
            onCompletion: model.importGameFolder
        )
        .alert("Tracking & Sensors", isPresented: $isShowingHostDetails) {
            Button("Close", role: .cancel) {}
        } message: {
            Text("Head: \(host.status)\nHands: \(host.handStatus)\nARKit requires a visible camera view. Hand input currently uses 2D camera-space landmarks, not a 3D OpenXR skeleton.")
        }
    }

    private var background: some View {
        ZStack {
            Color(red: 0.025, green: 0.035, blue: 0.065)
            RadialGradient(colors: [accent.opacity(0.22), .clear], center: .topTrailing, startRadius: 12, endRadius: 440)
            RadialGradient(colors: [Color.purple.opacity(0.13), .clear], center: .bottomLeading, startRadius: 4, endRadius: 360)
        }
        .ignoresSafeArea()
    }

    private var launcher: some View {
        VStack(spacing: 0) {
            header
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    overviewCard
                    gameCard
                    actionGrid
                    trackingCard
                    runtimeFooter
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 28)
            }
            bottomBar
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(LinearGradient(colors: [accent, Color(red: 0.28, green: 0.42, blue: 0.95)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 48, height: 48)
                Image(systemName: "visionpro")
                    .font(.system(size: 23, weight: .semibold))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("WINEVISION")
                    .font(.system(size: 18, weight: .black, design: .rounded))
                    .tracking(1.6)
                Text("VR GAME LAUNCHER")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(2.1)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                isShowingHostDetails = true
            } label: {
                Image(systemName: "sensor.tag.radiowaves.forward")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 42, height: 42)
                    .background(.white.opacity(0.07), in: Circle())
                    .overlay(Circle().stroke(.white.opacity(0.08), lineWidth: 1))
            }
            .accessibilityLabel("Tracking and sensor status")
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 14)
    }

    private var overviewCard: some View {
        HStack(spacing: 12) {
            statusMetric(title: "SESSION", value: model.sessionStatus, icon: "waveform.path", tint: model.hasAcceptedLaunch ? .green : accent)
            Rectangle().fill(.white.opacity(0.12)).frame(width: 1, height: 34)
            statusMetric(title: "LIBRARY", value: "\(model.library.count) profiles", icon: "square.grid.2x2", tint: .purple)
            Rectangle().fill(.white.opacity(0.12)).frame(width: 1, height: 34)
            statusMetric(title: "TRANSFERRED", value: "\(model.transferredGames.count) games", icon: "arrow.down.circle", tint: .cyan)
        }
        .padding(15)
        .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(.white.opacity(0.08), lineWidth: 1))
    }

    private func statusMetric(title: String, value: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundStyle(tint)
            Text(title).font(.system(size: 8, weight: .heavy, design: .rounded)).tracking(1.2).foregroundStyle(.secondary)
            Text(value).font(.system(size: 10, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var gameCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label("NOW PLAYING", systemImage: "gamecontroller.fill")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(accent)
                Spacer()
                Text("iOS HOST")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.08), in: Capsule())
            }
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.14, green: 0.30, blue: 0.52), Color(red: 0.10, green: 0.12, blue: 0.25)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 76, height: 86)
                    Image(systemName: model.manifest == nil ? "gamecontroller" : "cube.transparent")
                        .font(.system(size: 30, weight: .medium))
                        .foregroundStyle(accent)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.manifest?.title ?? "Choose your first game")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .lineLimit(2)
                    Text(model.gameFolderName ?? model.manifestName ?? "No game package selected")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Circle().fill(model.canLaunch ? .green : .orange).frame(width: 6, height: 6)
                        Text(model.canLaunch ? "READY TO LAUNCH" : "SETUP REQUIRED")
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .tracking(1)
                            .foregroundStyle(model.canLaunch ? .green : .orange)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 18)

            if let error = model.launchError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .padding(.top, 12)
            } else if let reason = model.launchUnavailableReason {
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }

            Button {
                Task { await startGame() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "play.fill").font(.system(size: 14, weight: .black))
                    Text(model.isLaunching ? "STARTING RUNTIME…" : "LAUNCH IN VR")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .tracking(1.4)
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(height: 52)
                .background(LinearGradient(colors: [accent.opacity(model.canLaunch ? 1 : 0.45), Color(red: 0.25, green: 0.42, blue: 0.88).opacity(model.canLaunch ? 1 : 0.45)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            }
            .disabled(!model.canLaunch || model.presentationModeDraft != .immersiveVR)
            .padding(.top, 18)
        }
        .padding(18)
        .background(LinearGradient(colors: [.white.opacity(0.095), .white.opacity(0.035)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(.white.opacity(0.12), lineWidth: 1))
    }

    private var actionGrid: some View {
        VStack(alignment: .leading, spacing: 11) {
            sectionHeading("GAME SETUP", subtitle: "Import a manifest and select the game directory")
            HStack(spacing: 10) {
                actionTile(title: "Import Manifest", subtitle: "Windows VR JSON", icon: "doc.badge.plus", tint: .cyan) {
                    importingManifest = true
                }
                actionTile(title: "Game Folder", subtitle: "Select game files", icon: "folder.badge.plus", tint: .purple) {
                    importingGameFolder = true
                }
            }
            Button {
                do { try model.selectVRSmoke() }
                catch { model.presentLibraryError(error) }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "cube.transparent")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.mint)
                        .frame(width: 40, height: 40)
                        .background(.mint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Built-in VR Test").font(.system(size: 13, weight: .bold))
                        Text("Check the stereo compositor without importing a game")
                            .font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(.tertiary)
                }
                .padding(12)
                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.07), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(!model.canChangeSelection)
        }
    }

    private func actionTile(title: String, subtitle: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 38, height: 38)
                    .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 12, weight: .bold))
                    Text(subtitle).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(.white.opacity(0.08), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!model.canChangeSelection)
    }

    private var trackingCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeading("TRACKING SYSTEM", subtitle: "Live sensor and hand input status")
            HStack(spacing: 10) {
                sensorRow(icon: "viewfinder", title: "ARKit Head Tracking", value: host.status, tint: accent)
                sensorRow(icon: "hand.raised.fingers.spread", title: "Hand Input", value: host.handStatus, tint: .purple)
            }
        }
        .padding(16)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(.white.opacity(0.08), lineWidth: 1))
    }

    private func sensorRow(icon: String, title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(tint)
            Text(title).font(.system(size: 10, weight: .bold))
            Text(value).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
        .padding(11)
        .background(.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 14))
    }

    private var runtimeFooter: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "cpu").foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text("RUNTIME STATUS").font(.system(size: 9, weight: .heavy, design: .rounded)).tracking(1.3).foregroundStyle(.secondary)
                Text(model.runtimeStatus).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.8))
            }
            Spacer()
            Text("D3D11 BASELINE").font(.system(size: 8, weight: .heavy, design: .rounded)).tracking(0.8).foregroundStyle(.orange).padding(.horizontal, 8).padding(.vertical, 5).background(.orange.opacity(0.1), in: Capsule())
        }
        .padding(.horizontal, 4)
    }

    private func sectionHeading(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 11, weight: .black, design: .rounded)).tracking(1.5)
            Text(subtitle).font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }

    private var bottomBar: some View {
        HStack {
            Label("HOME", systemImage: "square.grid.2x2.fill")
                .foregroundStyle(accent)
            Spacer()
            Text("WINEVISION VR  •  iOS")
                .foregroundStyle(.white.opacity(0.35))
            Spacer()
            Label("STEREO", systemImage: "rectangle.split.2x1")
                .foregroundStyle(.white.opacity(0.6))
        }
        .font(.system(size: 9, weight: .heavy, design: .rounded))
        .tracking(1)
        .padding(.horizontal, 20)
        .padding(.vertical, 13)
        .background(.ultraThinMaterial)
    }

    private var activeSession: some View {
        VStack {
            HStack {
                Label("VR SESSION ACTIVE", systemImage: "viewfinder")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.2)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 9)
                    .background(.ultraThinMaterial, in: Capsule())
                Spacer()
                Button(role: .destructive) {
                    Task { await model.stop() }
                } label: {
                    Label("STOP", systemImage: "stop.fill")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.isStopping || model.stopRequested)
            }
            Spacer()
            VStack(spacing: 8) {
                ProgressView()
                Text(model.runtimeStatus).font(.caption).foregroundStyle(.secondary)
            }
            .padding(18)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
            Spacer()
        }
        .padding(18)
    }

    @MainActor
    private func startGame() async {
        guard model.presentationModeDraft == .immersiveVR else { return }
        await model.launch {
            host.start()
            model.iosPresentationDidOpen()
            try await model.waitForCompositorReady()
        }
    }
}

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

    var body: some View {
        ZStack {
            IOSVRHostView(controller: host).ignoresSafeArea()
            if model.hasAcceptedLaunch {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button(role: .destructive) {
                            Task { await model.stop() }
                        } label: {
                            Image(systemName: "stop.fill")
                                .font(.headline)
                                .padding(14)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.isStopping || model.stopRequested)
                    }
                }
                .padding(20)
            } else {
                VStack(spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("WineVision VR").font(.headline)
                            Text(host.status).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            isShowingHostDetails.toggle()
                        } label: {
                            Image(systemName: "hand.raised.fingers.spread").font(.title3)
                        }
                        .accessibilityLabel("Tracking status")
                    }
                    .padding(12)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    
                    Spacer()
    
                    VStack(alignment: .leading, spacing: 12) {
                        Text(model.manifest?.title ?? "Select a Windows VR game")
                            .font(.title3.bold())
                        if let error = model.launchError {
                            Text(error).font(.footnote).foregroundStyle(.red)
                        } else if let reason = model.launchUnavailableReason, model.manifest != nil {
                            Text(reason).font(.footnote).foregroundStyle(.secondary)
                        }
    
                        HStack {
                            Button("Import manifest") { importingManifest = true }
                                .buttonStyle(.bordered)
                            Button("Game folder") { importingGameFolder = true }
                                .buttonStyle(.bordered)
                        }
    
                        HStack {
                            Button {
                                do { try model.selectVRSmoke() }
                                catch { model.presentLibraryError(error) }
                            } label: {
                                Label("Built-in VR test", systemImage: "cube.transparent")
                            }
                            .buttonStyle(.bordered)
                            .disabled(!model.canChangeSelection)
    
                            Spacer()
    
                            if model.hasAcceptedLaunch {
                                Button(role: .destructive) {
                                    Task { await model.stop() }
                                } label: {
                                    Label("Stop", systemImage: "stop.fill")
                                }
                                .buttonStyle(.bordered)
                                .disabled(model.isStopping || model.stopRequested)
                            } else {
                                Button {
                                    Task { await startGame() }
                                } label: {
                                    Label(model.isLaunching ? "Starting…" : "Play", systemImage: "play.fill")
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(!model.canLaunch || model.presentationModeDraft != .immersiveVR)
                            }
                        }
    
                        Text(host.handStatus)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 18)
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
        .alert("Tracking", isPresented: $isShowingHostDetails) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Head: \(host.status)\nHands: \(host.handStatus)\nHand input is currently camera-space gesture input, not 3D OpenXR hand joints.")
        }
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

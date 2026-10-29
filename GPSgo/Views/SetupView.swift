import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SetupView: View {
    @EnvironmentObject private var pairing: PairingStore
    @EnvironmentObject private var spoof: SpoofController
    @Environment(\.dismiss) private var dismiss

    @State private var importing = false
    @State private var message: String?
    @State private var vpnUp = Tunnel.looksConnected
    @State private var imageReady = false
    @State private var address = Tunnel.address
    @State private var confirmRemove = false

    private let refresh = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    step(1, "Developer Mode is on",
                         detail: "Settings → Privacy & Security → Developer Mode. It appears after SideStore installs an app.",
                         done: nil)
                }

                Section {
                    step(2, "Pairing file imported",
                         detail: pairing.hasPairingFile
                            ? "Imported \(pairing.importedAt?.formatted(date: .abbreviated, time: .shortened) ?? "")."
                            : "On the PC: iloader → Manage Pairing File → Export (or idevice_pair → Remote pairing). Send the file to this iPhone, then import it here — or drop it in Files → On My iPhone → GPSgo.",
                         done: pairing.hasPairingFile)
                    Button {
                        importing = true
                    } label: {
                        Label(pairing.hasPairingFile ? "Replace pairing file" : "Import pairing file",
                              systemImage: "square.and.arrow.down")
                    }
                    Button {
                        do { try pairing.importFromClipboard(); message = "Pairing file imported." }
                        catch { message = error.localizedDescription }
                    } label: {
                        Label("Paste pairing file from clipboard", systemImage: "doc.on.clipboard")
                    }
                    if !pairing.hasPairingFile, let problem = pairing.folderProblem {
                        Text(problem).font(.footnote).foregroundStyle(.red)
                    }
                    if pairing.hasPairingFile {
                        Button(role: .destructive) { confirmRemove = true } label: {
                            Label("Remove pairing file", systemImage: "trash")
                        }
                    }
                }

                Section {
                    step(3, "LocalDevVPN connected",
                         detail: vpnUp
                            ? "Tunnel is up."
                            : "Free on the App Store. Open it and tap Connect, then come back. Leave it on while spoofing.",
                         done: vpnUp)
                    Button {
                        Tunnel.openApp()
                    } label: {
                        Label(Tunnel.isInstalled ? "Open LocalDevVPN" : "Get LocalDevVPN", systemImage: "network")
                    }
                }

                Section {
                    step(4, "Developer disk image downloaded",
                         detail: imageReady
                            ? "Ready (\(DiskImageStore.useCryptex ? "iOS 26.4+ cryptex" : "personalized") version)."
                            : "About 20 MB, downloaded once. GPSgo mounts it automatically when needed.",
                         done: imageReady)
                    Button {
                        spoof.downloadDiskImage()
                    } label: {
                        Label(imageReady ? "Download again" : "Download now", systemImage: "arrow.down.circle")
                    }
                }

                Section {
                    Button {
                        spoof.testConnection()
                    } label: {
                        Label("Test connection", systemImage: "checkmark.seal")
                    }
                    .disabled(!pairing.hasPairingFile)
                } footer: {
                    Text("Connects to this iPhone's location service without moving you. Check the log below for the result.")
                }

                Section("Advanced") {
                    HStack {
                        Text("Tunnel address")
                        Spacer()
                        TextField(Tunnel.defaultAddress, text: $address)
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.numbersAndPunctuation)
                            .autocorrectionDisabled()
                            .onSubmit { Tunnel.address = address }
                    }
                    Text("Only change this if you changed the device IP inside LocalDevVPN.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    if spoof.logLines.isEmpty {
                        Text("Nothing yet.").foregroundStyle(.secondary)
                    }
                    ForEach(Array(spoof.logLines.suffix(80).enumerated().reversed()), id: \.offset) { item in
                        Text(item.element)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                    }
                } header: {
                    HStack {
                        Text("Log")
                        Spacer()
                        Button("Copy") { UIPasteboard.general.string = spoof.logLines.joined(separator: "\n") }
                            .font(.caption)
                        Button("Clear") { spoof.clearLog() }
                            .font(.caption)
                    }
                }
            }
            .navigationTitle("Setup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        Tunnel.address = address
                        dismiss()
                    }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.propertyList, .data, .item]) { result in
                switch result {
                case .success(let url):
                    do { try pairing.importFile(at: url); message = "Pairing file imported." }
                    catch { message = error.localizedDescription }
                case .failure(let error):
                    message = error.localizedDescription
                }
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil },
                                                       set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            }
            .confirmationDialog("Remove the pairing file?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { pairing.remove() }
            } message: {
                Text("You'd need your PC again to make a new one.")
            }
            .onAppear { refreshChecks() }
            .onReceive(refresh) { _ in refreshChecks() }
        }
    }

    private func refreshChecks() {
        vpnUp = Tunnel.looksConnected
        imageReady = DiskImageStore.isReady
        pairing.refresh()
    }

    private func step(_ number: Int, _ title: String, detail: String, done: Bool?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle()
                    .fill(done == true ? Color.brand : Color.secondary.opacity(0.2))
                    .frame(width: 28, height: 28)
                if done == true {
                    Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white)
                } else {
                    Text("\(number)").font(.caption.weight(.bold))
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var manager: WLEDManager
    @ObservedObject var webViewCache: WLEDWebViewCache
    @State private var newName = ""
    @State private var newIP = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Add New Device")) {
                    TextField("Name", text: $newName)
                    TextField("IP or Hostname", text: $newIP)
                        .keyboardType(.URL)

                    Button("Add") {
                        let device = WLEDDevice(
                            name: newName.trimmingCharacters(in: .whitespacesAndNewlines),
                            ip: newIP.trimmingCharacters(in: .whitespacesAndNewlines),
                            additionMethod: .manual
                        )
                        guard !device.name.isEmpty, !device.ip.isEmpty else { return }

                        if !manager.devices.contains(device) {
                            manager.devices.append(device)
                        }
                        newName = ""
                        newIP = ""
                    }
                }

                Section(header: Text("Your Devices")) {
                    Button {
                        manager.selectedDevice = WLEDDevice(name: "AP Mode", ip: "4.3.2.1")
                        dismiss()
                    } label: {
                        HStack {
                            Text("AP Mode")
                            Spacer()
                            if manager.selectedDevice?.ip == "4.3.2.1" {
                                Image(systemName: "checkmark")
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    ForEach(manager.devices) { device in
                        NavigationLink {
                            DeviceManagementView(manager: manager, webViewCache: webViewCache, device: device)
                        } label: {
                            HStack {
                                Text(device.name)
                                Spacer()
                                if manager.selectedDevice?.id == device.id {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Section(
                    header: HStack {
                        Text("Discovered Devices")
                        Spacer()
                        if manager.isSearching {
                            ProgressView()
                        } else {
                            Button {
                                manager.startDiscovery()
                            } label: {
                                Image(systemName: "arrow.clockwise")
                            }
                            .accessibilityLabel("Refresh Discovered Devices")
                        }
                    }
                ) {
                    if manager.isSearching {
                        Text("Searching...")
                            .foregroundStyle(.secondary)
                    } else if manager.discoveredDevices.isEmpty {
                        Text("No WLED devices found")
                            .foregroundStyle(.secondary)
                    }

                    ForEach(manager.discoveredDevices, id: \.ip) { device in
                        Button {
                            if let savedDevice = manager.devices.first(where: { $0.ip == device.ip }) {
                                manager.selectedDevice = savedDevice
                            } else {
                                manager.devices.append(device)
                                manager.selectedDevice = device
                            }
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(device.name)
                                    Text(device.ip)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if manager.selectedDevice?.ip == device.ip {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                Section {
                    HStack {
                        Spacer()
                        Link(
                            "Github (Not Public, Yet)",
                            destination: URL(string: "https://github.com/Kyguyog/RGB-Desk-Fan?tab=readme-ov-file")!
                        )
                        .foregroundStyle(.blue)
                        Spacer()
                    }
                    .listRowSeparator(.hidden)
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

import SwiftUI

struct DeviceSidebar: View {
    @ObservedObject var manager: WLEDManager
    let isAPModeReachable: Bool

    var body: some View {
        VStack(spacing: 0) {
            List {
                Section("Devices") {
                    if isAPModeReachable {
                        Button {
                            manager.selectedDevice = WLEDDevice(name: "AP Mode", ip: "4.3.2.1")
                        } label: {
                            DeviceSidebarRow(
                                name: "AP Mode",
                                address: "4.3.2.1",
                                isSelected: manager.selectedDevice?.ip == "4.3.2.1"
                            )
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(
                            manager.selectedDevice?.ip == "4.3.2.1"
                                ? Color.accentColor.opacity(0.12)
                                : Color.clear
                        )
                    }

                    ForEach(manager.devices.filter { $0.showOnHome != false }) { device in
                        Button {
                            manager.selectedDevice = device
                        } label: {
                            DeviceSidebarRow(
                                name: device.name,
                                address: device.ip,
                                isSelected: manager.selectedDevice?.ip == device.ip
                            )
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(
                            manager.selectedDevice?.ip == device.ip
                                ? Color.accentColor.opacity(0.12)
                                : Color.clear
                        )
                    }

                    if !isAPModeReachable && manager.devices.isEmpty {
                        Text("No WLED devices found")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.sidebar)

            Button {
                manager.startDiscovery()
            } label: {
                Label(
                    manager.isSearching ? "Searching…" : "Find Devices",
                    systemImage: manager.isSearching ? "dot.radiowaves.left.and.right" : "arrow.clockwise"
                )
            }
            .disabled(manager.isSearching)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .navigationTitle("Devices")
    }
}

private struct DeviceSidebarRow: View {
    let name: String
    let address: String
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(name)
                    .font(.body)
                    .lineLimit(1)
                Text(address)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if isSelected {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tint)
            }
        }
        .contentShape(Rectangle())
        .padding(.vertical, 4)
    }
}


import MapKit
import SwiftUI

struct LocationView: View {
    private struct Place: Identifiable {
        let id = UUID()
        let name: String
        let address: String
        let coordinate: CLLocationCoordinate2D
        let correctedCoordinate: CLLocationCoordinate2D?

        var coordinates: String {
            Self.format(coordinate)
        }

        var sentCoordinates: String? {
            correctedCoordinate.map(Self.format)
        }

        var deviceCoordinate: CLLocationCoordinate2D {
            correctedCoordinate ?? coordinate
        }

        private static func format(_ coordinate: CLLocationCoordinate2D) -> String {
            String(
                format: "%.6f, %.6f",
                locale: Locale(identifier: "en_US_POSIX"),
                coordinate.latitude,
                coordinate.longitude
            )
        }
    }

    private enum Action {
        case refresh
        case set(Place)
        case clear
    }

    private struct Feedback {
        let message: String
        var isError = false
    }

    @State private var phones: [USBPhone] = []
    @State private var phoneID: String?
    @State private var deviceBusy = false
    @State private var deviceFeedback: Feedback?
    @State private var query = ""
    @State private var searching = false
    @State private var searchError: String?
    @State private var results: [Place] = []
    @State private var selectedPlaceID: UUID?
    @State private var camera: MapCameraPosition = .automatic

    private var selectedPlace: Place? {
        results.first { $0.id == selectedPlaceID }
    }

    var body: some View {
        VStack(spacing: 0) {
            deviceHeader
            Divider()
            HSplitView {
                searchPanel
                    .frame(minWidth: 300, idealWidth: 335, maxWidth: 385)
                mapPanel
                    .frame(minWidth: 400, maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            footer
        }
        .frame(minWidth: 790, minHeight: 510)
        .tint(.teal)
        .task { if phones.isEmpty { perform(.refresh) } }
    }

    private var deviceHeader: some View {
        HStack(spacing: 14) {
            Label("USB 定位", systemImage: "location.circle")
                .font(.title2.weight(.semibold))
            Spacer()
            if phones.isEmpty {
                Label("等待 USB iPhone", systemImage: "iphone")
                    .foregroundStyle(.secondary)
            } else {
                Picker("iPhone", selection: $phoneID) {
                    Text("选择 iPhone").tag(nil as String?)
                    ForEach(phones) { phone in
                        Text(phone.label).tag(Optional(phone.id))
                    }
                }
                .frame(maxWidth: 300)
                .disabled(deviceBusy)
            }
            Button("检测设备", systemImage: "arrow.clockwise") { perform(.refresh) }
                .disabled(deviceBusy)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(.bar)
    }

    private var searchPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("目的地")
                .font(.headline)
            HStack(spacing: 8) {
                TextField("输入地址或地点", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(search)
                Button("搜索", action: search)
                    .disabled(searching || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if searching {
                ProgressView("正在搜索地址")
                    .controlSize(.small)
            } else if let searchError {
                Text(searchError)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            } else if results.isEmpty {
                Text("搜索地址后在地图上核对位置。")
                    .foregroundStyle(.secondary)
            }
            if results.isEmpty {
                Spacer()
            } else {
                List(selection: $selectedPlaceID) {
                    ForEach(results) { place in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(place.name)
                                .font(.body.weight(.medium))
                            Text(place.address.isEmpty ? place.coordinates : place.address)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 5)
                        .tag(place.id)
                    }
                }
                .listStyle(.plain)
                .accessibilityLabel("地址搜索结果")
            }
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor))
        .onChange(of: query) {
            searchError = nil
            results = []
            selectedPlaceID = nil
        }
        .onChange(of: selectedPlaceID) {
            guard let place = selectedPlace else { return }
            camera = .region(MKCoordinateRegion(
                center: place.coordinate, latitudinalMeters: 1_400, longitudinalMeters: 1_400
            ))
        }
    }

    private var mapPanel: some View {
        Map(position: $camera) {
            if let place = selectedPlace {
                Marker(place.name, coordinate: place.coordinate)
                    .tint(.teal)
            }
        }
        .mapControls {
            MapCompass()
            MapScaleView()
        }
        .overlay(alignment: .topLeading) {
            if let place = selectedPlace {
                VStack(alignment: .leading, spacing: 3) {
                    Text("地图 \(place.coordinates)")
                    if let sent = place.sentCoordinates {
                        Text("发送 \(sent)")
                    }
                }
                .font(.callout.monospacedDigit())
                .padding(8)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 7))
                .padding(12)
                .allowsHitTesting(false)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(14)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if deviceBusy {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("正在与 iPhone 通信")
            }
            Text(deviceFeedback?.message ?? "用数据线连接并解锁 iPhone。")
                .font(.callout)
                .foregroundStyle(deviceFeedback?.isError == true ? Color.red : Color.secondary)
                .lineLimit(3)
                .textSelection(.enabled)
                .help(deviceFeedback?.message ?? "用数据线连接并解锁 iPhone。")
            Spacer()
            Button("恢复真实定位") { perform(.clear) }
                .disabled(deviceBusy)
            Button("设置位置") {
                if let place = selectedPlace { perform(.set(place)) }
            }
            .buttonStyle(.borderedProminent)
            .disabled(deviceBusy || searching || selectedPlace == nil)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private func search() {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty, !searching else { return }
        searching = true
        searchError = nil
        results = []
        selectedPlaceID = nil

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = term
        Task {
            defer { searching = false }
            do {
                let response = try await MKLocalSearch(request: request).start()
                guard term == query.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
                results = response.mapItems.prefix(6).compactMap { item in
                    let coordinate: CLLocationCoordinate2D
                    let address: String
                    let regionCode: String?
                    if #available(macOS 26.0, *) {
                        coordinate = item.location.coordinate
                        address = item.address?.fullAddress ?? ""
                        regionCode = item.addressRepresentations?.region?.identifier
                    } else {
                        coordinate = item.placemark.coordinate
                        address = item.placemark.title ?? ""
                        regionCode = item.placemark.countryCode
                    }
                    guard CLLocationCoordinate2DIsValid(coordinate) else { return nil }
                    let correctedCoordinate = regionCode == "CN"
                        ? MainlandMapCoordinates.gpsCoordinate(for: coordinate)
                        : nil
                    return Place(
                        name: item.name ?? term,
                        address: address,
                        coordinate: coordinate,
                        correctedCoordinate: correctedCoordinate
                    )
                }
                if results.count == 1 { selectedPlaceID = results.first?.id }
                if results.isEmpty { searchError = "没有找到地址。请补充城市或街道。" }
            } catch {
                if term == query.trimmingCharacters(in: .whitespacesAndNewlines) {
                    searchError = "地址搜索失败。\(error.localizedDescription)"
                }
            }
        }
    }

    private func perform(_ action: Action) {
        guard !deviceBusy else { return }
        let previousID = phoneID
        deviceBusy = true
        deviceFeedback = nil

        Task {
            defer { deviceBusy = false }
            do {
                let deviceControl = try await DeviceControl.resolve()
                phones = try await deviceControl.phones()
                let previous = phones.first { $0.id == previousID }
                let phone = previous ?? (phones.count == 1 ? phones.first : nil)
                if case .refresh = action {
                    phoneID = phone?.id
                    return
                }

                if previousID != nil, previous == nil {
                    phoneID = nil
                    throw DeviceError.disconnected
                }
                guard !phones.isEmpty else { throw DeviceError.noPhone }
                guard let phone else { throw DeviceError.choosePhone }
                phoneID = phone.id
                guard phone.developerMode != "disabled" else { throw DeviceError.developerModeOff }

                switch action {
                case .refresh:
                    break
                case .set(let place):
                    let coordinate = place.deviceCoordinate
                    try await deviceControl.set(
                        phone, latitude: coordinate.latitude, longitude: coordinate.longitude
                    )
                    deviceFeedback = Feedback(message: "已设置模拟位置至「\(place.name)」。")
                case .clear:
                    try await deviceControl.clear(phone)
                    deviceFeedback = Feedback(message: "已恢复真实定位。")
                }
            } catch {
                deviceFeedback = Feedback(message: error.localizedDescription, isError: true)
            }
        }
    }
}

private enum MainlandMapCoordinates {
    // Keep the GCJ-02 coordinate for the map marker; the device receives WGS-84.
    static func gpsCoordinate(for point: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        var estimate = point
        for _ in 0..<4 {
            let shift = mapShift(at: estimate)
            estimate.latitude = point.latitude - shift.latitude
            estimate.longitude = point.longitude - shift.longitude
        }
        return estimate
    }

    private static func mapShift(at point: CLLocationCoordinate2D) -> (latitude: Double, longitude: Double) {
        let x = point.longitude - 105
        let y = point.latitude - 35
        let waveScale = 2.0 / 3.0
        let sharedWave = waveScale * (20 * sin(6 * x * .pi) + 20 * sin(2 * x * .pi))

        let latitudeWave = waveScale * (
            20 * sin(y * .pi) + 40 * sin(y * .pi / 3)
            + 160 * sin(y * .pi / 12) + 320 * sin(y * .pi / 30)
        )
        let longitudeWave = waveScale * (
            20 * sin(x * .pi) + 40 * sin(x * .pi / 3)
            + 150 * sin(x * .pi / 12) + 300 * sin(x * .pi / 30)
        )
        let latitudeShift = -100 + 2 * x + 3 * y + 0.2 * y * y + 0.1 * x * y
            + 0.2 * sqrt(abs(x)) + sharedWave + latitudeWave
        let longitudeShift = 300 + x + 2 * y + 0.1 * x * x + 0.1 * x * y
            + 0.1 * sqrt(abs(x)) + sharedWave + longitudeWave

        let semiMajorAxis = 6_378_245.0
        let eccentricitySquared = 0.006693421622965943
        let latitudeRadians = point.latitude * .pi / 180
        let sine = sin(latitudeRadians)
        let denominator = 1 - eccentricitySquared * sine * sine
        let meridianRadius = semiMajorAxis * (1 - eccentricitySquared) / (denominator * sqrt(denominator))
        let parallelRadius = semiMajorAxis * cos(latitudeRadians) / sqrt(denominator)
        return (latitudeShift * 180 / (meridianRadius * .pi), longitudeShift * 180 / (parallelRadius * .pi))
    }
}

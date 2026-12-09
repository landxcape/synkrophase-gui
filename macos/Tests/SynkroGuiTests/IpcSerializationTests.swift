import XCTest
@testable import SynkroGui

final class IpcSerializationTests: XCTestCase {
    func testDecodePlaybackState() throws {
        let json = """
        {
            "is_playing": true,
            "position_us": 45500000,
            "rate": 1.0,
            "metadata": {
                "title": "Midnight City",
                "artist": "M83",
                "album": "Hurry Up, We're Dreaming",
                "duration_us": 243000000
            }
        }
        """.data(using: .utf8)!

        let state = try JSONDecoder().decode(PlaybackState.self, from: json)
        XCTAssertTrue(state.isPlaying)
        XCTAssertEqual(state.positionUs, 45500000)
        XCTAssertEqual(state.rate, 1.0)
        XCTAssertEqual(state.metadata?.title, "Midnight City")
        XCTAssertEqual(state.metadata?.artist, "M83")
        XCTAssertEqual(state.metadata?.durationUs, 243000000)
    }

    func testDecodePeerInfo() throws {
        let json = """
        [
            {
                "device_id": "a3f290d1-0000-0000-0000-000000000000",
                "name": "MacBook-Air",
                "role": "Moderator",
                "clock_offset_us": 12,
                "last_seen_epoch_ms": 1729312000000
            }
        ]
        """.data(using: .utf8)!

        let peers = try JSONDecoder().decode([PeerInfo].self, from: json)
        XCTAssertEqual(peers.count, 1)
        XCTAssertEqual(peers[0].name, "MacBook-Air")
        XCTAssertEqual(peers[0].role, .moderator)
        XCTAssertEqual(peers[0].clockOffsetUs, 12)
    }

    func testDecodeDriftMetrics() throws {
        let json = """
        {
            "offset_us": -150,
            "status": "InSync",
            "target_position_us": 45500000,
            "measured_position_us": 45500150
        }
        """.data(using: .utf8)!

        let drift = try JSONDecoder().decode(DriftMetrics.self, from: json)
        XCTAssertEqual(drift.offsetUs, -150)
        XCTAssertEqual(drift.status, "InSync")
        XCTAssertEqual(drift.targetPositionUs, 45500000)
    }

    func testDecodeDaemonStatusSnapshot() throws {
        let json = """
        {
            "room_code": "ALPHA9",
            "role": "Leader",
            "self_id": "9b1deb4d-3b7d-4bad-9bdd-2b0d7b3dcb6d",
            "device_name": "Host-Mac",
            "leader_id": "9b1deb4d-3b7d-4bad-9bdd-2b0d7b3dcb6d",
            "leader_addr": "192.168.1.100:5871",
            "is_playing": false,
            "position_sec": 12.5,
            "track_title": "Intro",
            "track_artist": "The xx",
            "track_album": "xx",
            "duration_sec": 127.0,
            "clock_offset_us": 0,
            "drift_offset_us": 0,
            "drift_status": "Idle",
            "peers": []
        }
        """.data(using: .utf8)!

        let status = try JSONDecoder().decode(DaemonStatusSnapshot.self, from: json)
        XCTAssertEqual(status.roomCode, "ALPHA9")
        XCTAssertEqual(status.role, .leader)
        XCTAssertFalse(status.isPlaying)
        XCTAssertEqual(status.positionSec, 12.5)
        XCTAssertEqual(status.trackTitle, "Intro")
    }

    func testEncodeIpcRequest() throws {
        let request = IpcRequest(
            id: 42,
            method: "seek",
            params: .dictionary(["position_sec": .double(30.5)])
        )

        let data = try JSONEncoder().encode(request)
        let jsonString = String(data: data, encoding: .utf8)!

        XCTAssertTrue(jsonString.contains("\"id\":42"))
        XCTAssertTrue(jsonString.contains("\"method\":\"seek\""))
        XCTAssertTrue(jsonString.contains("30.5"))
    }

    func testDaemonLaunchModeArguments() {
        let hostDefault = SynkroViewModel.DaemonLaunchMode.host(roomCode: nil)
        XCTAssertEqual(hostDefault.arguments, ["daemon", "start", "host"])

        let hostWithCode = SynkroViewModel.DaemonLaunchMode.host(roomCode: "DEMO9")
        XCTAssertEqual(hostWithCode.arguments, ["daemon", "start", "host", "DEMO9"])

        let joinMode = SynkroViewModel.DaemonLaunchMode.join(roomCode: "ROOM12")
        XCTAssertEqual(joinMode.arguments, ["daemon", "start", "join", "ROOM12"])

        let joinWithAddr = SynkroViewModel.DaemonLaunchMode.join(roomCode: "ROOM12", leaderAddr: "192.168.1.50:5871")
        XCTAssertEqual(joinWithAddr.arguments, ["daemon", "start", "join", "ROOM12", "--leader-addr", "192.168.1.50:5871"])
    }

    func testJoinCredentialsParsing() {
        // Plain room code
        let pure = SynkroViewModel.JoinCredentials.parse("demo123")
        XCTAssertEqual(pure.roomCode, "DEMO123")
        XCTAssertNil(pure.leaderAddr)

        // CLI command with leader addr
        let cli = SynkroViewModel.JoinCredentials.parse("synkro join ALPHA9 --leader-addr 192.168.1.100:5871")
        XCTAssertEqual(cli.roomCode, "ALPHA9")
        XCTAssertEqual(cli.leaderAddr, "192.168.1.100:5871")

        // Synkro URL
        let uri = SynkroViewModel.JoinCredentials.parse("synkro://BETA4/join?leader=100.64.1.2:5871")
        XCTAssertEqual(uri.roomCode, "BETA4")
        XCTAssertEqual(uri.leaderAddr, "100.64.1.2:5871")

        // Shorthand room@addr
        let shorthand = SynkroViewModel.JoinCredentials.parse("gamma8@10.0.0.5:5871")
        XCTAssertEqual(shorthand.roomCode, "GAMMA8")
        XCTAssertEqual(shorthand.leaderAddr, "10.0.0.5:5871")
    }

    func testDecodeIpcResponseStatus() throws {
        let json = """
        {
            "id": 10,
            "result": {
                "room_code": "ROOM34C2",
                "role": "Leader",
                "self_id": "34c2dfe5-462d-4914-92a7-b05af8c74ced",
                "device_name": "shakyapurna",
                "leader_id": "34c2dfe5-462d-4914-92a7-b05af8c74ced",
                "leader_addr": null,
                "is_playing": true,
                "position_sec": 122.486,
                "track_title": "The Kill (Bury Me)",
                "track_artist": "Thirty Seconds to Mars",
                "track_album": "A Beautiful Lie",
                "duration_sec": 233.391006,
                "clock_offset_us": 0,
                "drift_offset_us": 0,
                "drift_status": "Locked (<80ms)",
                "peers": []
            }
        }
        """.data(using: .utf8)!

        let response = try JSONDecoder().decode(IpcResponse.self, from: json)
        guard let result = response.result else {
            XCTFail("result is nil")
            return
        }
        let encoded = try JSONEncoder().encode(result)
        let snapshot = try JSONDecoder().decode(DaemonStatusSnapshot.self, from: encoded)
        XCTAssertEqual(snapshot.roomCode, "ROOM34C2")
        XCTAssertEqual(snapshot.role, .leader)
        XCTAssertTrue(snapshot.isPlaying)
    }

    func testDecodePeerInfoWithOptionalEndpointsAndNetworkStats() throws {
        let peerJson = """
        {
            "device_id": "a3f290d1-0000-0000-0000-000000000000",
            "name": "LivingRoom",
            "role": "Moderator",
            "clock_offset_us": -25,
            "last_seen": 1729312000000,
            "session_addr": "192.168.1.42:5871",
            "clock_port": 5970
        }
        """.data(using: .utf8)!

        let peer = try JSONDecoder().decode(PeerInfo.self, from: peerJson)
        XCTAssertEqual(peer.sessionAddr, "192.168.1.42:5871")
        XCTAssertEqual(peer.clockPort, 5970)

        let statsJson = """
        {
            "rtt_us": 1200,
            "srtt_us": 1350,
            "rttvar_us": 200,
            "rto_us": 50000,
            "stale_anchors_dropped": 2,
            "clock_samples_lost": 1
        }
        """.data(using: .utf8)!

        let stats = try JSONDecoder().decode(NetworkStats.self, from: statsJson)
        XCTAssertEqual(stats.rttUs, 1200)
        XCTAssertEqual(stats.srttUs, 1350)
        XCTAssertEqual(stats.rttvarUs, 200)
        XCTAssertEqual(stats.rtoUs, 50000)
        XCTAssertEqual(stats.staleAnchorsDropped, 2)
        XCTAssertEqual(stats.clockSamplesLost, 1)
    }

    func testJoinCredentialsParsingExtended() {
        let cliMixed = SynkroViewModel.JoinCredentials.parse(
            "SYNKRO JOIN demo9 --Leader-Addr=10.0.0.2:5871 --leader-clock-port=5900"
        )
        XCTAssertEqual(cliMixed.roomCode, "DEMO9")
        XCTAssertEqual(cliMixed.leaderAddr, "10.0.0.2:5871")
        XCTAssertEqual(cliMixed.leaderClockPort, 5900)

        let uri = SynkroViewModel.JoinCredentials.parse(
            "SYNKRO://beta4/join?leader=100.64.1.2:5871&clock_port=5901"
        )
        XCTAssertEqual(uri.roomCode, "BETA4")
        XCTAssertEqual(uri.leaderAddr, "100.64.1.2:5871")
        XCTAssertEqual(uri.leaderClockPort, 5901)

        let launchArgs = SynkroViewModel.DaemonLaunchMode.join(
            roomCode: "BETA4",
            leaderAddr: "100.64.1.2:5871",
            leaderClockPort: 5901
        ).arguments
        XCTAssertEqual(launchArgs, [
            "daemon", "start", "join", "BETA4",
            "--leader-addr", "100.64.1.2:5871",
            "--leader-clock-port", "5901"
        ])
    }
}

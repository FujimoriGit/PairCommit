//
//  NearbyHandshakeTests.swift
//  PairCommit
//
//  Created by Daiki Fujimori on 2026/11/30
//

import Domain
import Foundation
import Testing

struct NearbyHandshakeTests {

    @Test("2台とも同じ役割を選ぶと、役割の重複でペアリングが失敗する", arguments: Role.allCases)
    func choosingTheSameRoleOnBothDevicesFailsPairing(chosen: Role) {
        let connected = NearbyHandshake(role: chosen).receiving(.connected)

        let handshake = connected.hearing(.role(chosen))

        #expect(handshake.phase == .failed(.sameRole(chosen)))
    }

    @Test("見届ける人が相手を探し始めると、相手とつながる前にペアの保存を始める")
    func managerStartsSavingThePairBeforeConnecting() {
        let handshake = NearbyHandshake(role: .manager)

        #expect(handshake.effects == [.prepareShare(ownerRole: .manager), .openChannel])
    }

    @Test("見届ける人が探し始めたときにペアを保存できなくても、つながったあとに保存できれば、そのペアを相手に送る")
    func managerSendsThePairSavedAfterConnectingWhenTheEarlySaveFailed() {
        let retrying = Self.managerSaving.receiving(.made(.failure(.offline)))

        let handshake = retrying.receiving(.made(.success(Self.shareURL)))

        #expect(handshake.effects.contains(.send(.share(Self.shareURL))))
    }

    @Test("相手を探している間に、見つけた相手とつなぐのに失敗すると、相手を探し直す")
    func failedConnectionWhileSearchingSearchesAgain() {
        let searching = NearbyHandshake(role: .player)

        let handshake = searching.receiving(.disconnected)

        #expect(handshake.phase == .searching)
        #expect(handshake.effects == [.reopenChannel])
    }

    @Test("相手とつながったあとで近くの端末を探すことが許可されていないと分かると、許可が要るとしてペアリングが失敗し、相手に失敗を知らせる")
    func missingPermissionAfterConnectingFailsPairingAndTellsThePartner() {
        let connected = NearbyHandshake(role: .manager).receiving(.connected)

        let handshake = connected.receiving(.notPermitted)

        #expect(handshake.phase == .failed(.external(.nearbyNotPermitted)))
        #expect(handshake.effects.contains(.send(.failure)))
    }

    @Test("見届ける人の側でペアを保存する容量が足りないと、相手の側でペアを保存してもらう")
    func managerHandsTheSaveOverToThePartnerWhenLackingSpace() {
        let handshake = Self.managerSaving.receiving(.made(.failure(.storageFull)))

        #expect(handshake.phase == .handedOver)
        #expect(handshake.effects == [.send(.handOver(.manager))])
    }

    @Test("相手の側でペアを保存してもらう途中で、相手から失敗を知らされると、容量不足でペアリングが失敗する")
    func partnerFailingAfterTheHandOverFailsPairingForLackOfSpace() {
        let handedOver = Self.managerSaving.receiving(.made(.failure(.storageFull)))

        let handshake = handedOver.hearing(.failure)

        #expect(handshake.phase == .failed(.external(.storageFull)))
    }

    @Test("相手とつながったあとで、相手から失敗を知らされると、相手の失敗でペアリングが失敗する")
    func partnerFailingAfterConnectingFailsPairing() {
        let connected = NearbyHandshake(role: .player).receiving(.connected)

        let handshake = connected.hearing(.failure)

        #expect(handshake.phase == .failed(.partnerFailed))
    }

    @Test("見届ける人は、保存したペアに相手が参加したと知らされると、ペアリングが完了する")
    func managerCompletesPairingWhenThePartnerAcknowledges() {
        let sent = Self.managerSaving.receiving(.made(.success(Self.shareURL)))

        let handshake = sent.hearing(.acknowledgement)

        #expect(handshake.phase == .done)
    }

    @Test("挑む人は、相手が保存したペアに参加している途中で近くの通信が切れても、参加を終えるとペアリングが完了する")
    func playerCompletesPairingWhenDisconnectedWhileJoining() {
        let joining = NearbyHandshake(role: .player)
            .receiving(.connected)
            .hearing(.role(.manager))
            .hearing(.share(Self.shareURL))
            .receiving(.disconnected)

        let handshake = joining.receiving(.accepted(.success(())))

        #expect(handshake.phase == .done)
    }

    @Test("見届ける人がペアを保存している途中で近くの通信が切れても、保存を終えるまでは登録中のままになる")
    func managerKeepsRegisteringWhenDisconnectedWhileSavingThePair() {
        let handshake = Self.managerSaving.receiving(.disconnected)

        #expect(handshake.phase == .sharing)
    }

    @Test("見届ける人が保存したペアを相手に送れないと、送れなかった理由でペアリングが失敗する")
    func managerFailsPairingWhenTheSavedPairCannotBeSent() {
        let saved = Self.managerSaving.receiving(.made(.success(Self.shareURL)))

        let handshake = saved.receiving(.notSent(.share(Self.shareURL), .disconnected))

        #expect(handshake.phase == .failed(.external(.disconnected)))
    }

    @Test("見届ける人は、保存したペアを相手に送ったあとで近くの通信が切れても、相手がそのペアに参加していればペアリングが完了する")
    func managerCompletesPairingWhenDisconnectedAfterThePartnerJoins() {
        let checking = Self.managerSaving
            .receiving(.made(.success(Self.shareURL)))
            .receiving(.disconnected)

        let handshake = checking.receiving(.partnerJoinChecked(.success(true)))

        #expect(handshake.phase == .done)
    }

    @Test("見届ける人が保存したペアを相手に送ったあとで近くの通信が切れ、相手がそのペアに参加しないまま確かめ終えると、切断でペアリングが失敗する")
    func managerFailsPairingWhenDisconnectedAndThePartnerNeverJoins() {
        let notJoined = NearbyHandshake.Input.partnerJoinChecked(.success(false))
        let lastCheck = Self.managerSaving
            .receiving(.made(.success(Self.shareURL)))
            .receiving(.disconnected)
            .receiving(notJoined)
            .receiving(notJoined)
            .receiving(notJoined)
            .receiving(notJoined)

        let handshake = lastCheck.receiving(notJoined)

        #expect(handshake.phase == .failed(.external(.disconnected)))
    }
}

// MARK: - Private

private extension NearbyHandshakeTests {
    static let shareURL = URL(fileURLWithPath: "/share")

    /// 見届ける人が、挑む人を選んだ相手とつながり、ペアを保存している途中。
    static var managerSaving: NearbyHandshake {
        NearbyHandshake(role: .manager)
            .receiving(.connected)
            .hearing(.role(.player))
    }
}

private extension NearbyHandshake {
    func hearing(_ message: NearbyMessage) -> Self {
        receiving(.received(message.text))
    }
}

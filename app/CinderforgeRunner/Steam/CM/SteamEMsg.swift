import Foundation

/// Steam3 message types used by logon, licences, PICS, and depot keys.
/// Numbers are Valve interface facts from the public steammessages protos.
enum SteamEMsg: UInt32, Equatable, Sendable {
    static let protoMask: UInt32 = 0x8000_0000

    case multi = 1
    case serviceMethod = 146
    case serviceMethodResponse = 147
    case serviceMethodCallFromClient = 151
    case clientHeartBeat = 703
    case clientLicenseList = 780
    case clientHello = 4006
    case clientGetDepotDecryptionKey = 5438
    case clientGetDepotDecryptionKeyResponse = 5439
    case clientLogon = 5514
    case clientLogOnResponse = 5515
    case clientLogOff = 5516
    case clientLoggedOff = 5517
    case clientPICSProductInfoRequest = 8903
    case clientPICSProductInfoResponse = 8904
    case clientPICSAccessTokenRequest = 8905
    case clientPICSAccessTokenResponse = 8906

    var masked: UInt32 { rawValue | Self.protoMask }

    static func stripped(_ raw: UInt32) -> UInt32 {
        raw & ~protoMask
    }

    static func isProtobuf(_ raw: UInt32) -> Bool {
        raw & protoMask != 0
    }
}

enum SteamServiceMethod: String, Sendable {
    case getManifestRequestCode = "ContentServerDirectory.GetManifestRequestCode#1"
    case getCDNAuthToken = "ContentServerDirectory.GetCDNAuthToken#1"
}

enum SteamEResult: Int32, Equatable, Sendable {
    case invalid = 0
    case ok = 1
    case fail = 2
    case noConnection = 3
    case invalidPassword = 5
    case loggedInElsewhere = 6
    case invalidProtocolVer = 7
    case invalidParam = 8
    case fileNotFound = 9
    case busy = 10
    case invalidState = 11
    case invalidName = 12
    case invalidEmail = 13
    case duplicateName = 14
    case accessDenied = 15
    case timeout = 16
    case banned = 17
    case accountNotFound = 18
    case invalidSteamID = 19
    case serviceUnavailable = 20
    case notLoggedOn = 21
    case pending = 22
    case encryptionFailure = 23
    case insufficientPrivilege = 24
    case limitExceeded = 25
    case revoked = 26
    case expired = 27
    case alreadyRedeemed = 28
    case duplicateRequest = 29
    case alreadyOwned = 30
    case ipNotFound = 31
    case persistFailed = 32
    case lockingFailed = 33
    case logonSessionReplaced = 34
    case connectFailed = 35
    case handshakeFailed = 36
    case ioFailure = 37
    case remoteDisconnect = 38
    case shoppingCartNotFound = 39
    case blocked = 40
    case ignored = 41
    case noMatch = 42
    case accountDisabled = 43
    case serviceReadOnly = 44
    case accountNotFeatured = 45
    case administratorOK = 46
    case contentVersion = 47
    case tryAnotherCM = 48
    case passwordRequiredToKickSession = 49
    case alreadyLoggedInElsewhere = 50
    case suspended = 51
    case cancelled = 52
    case dataCorruption = 53
    case diskFull = 54
    case remoteCallFailed = 55
    case passwordUnset = 56
    case externalAccountUnlinked = 57
    case psnTicketInvalid = 58
    case externalAccountAlreadyLinked = 59
    case remoteFileConflict = 60
    case illegalPassword = 61
    case sameAsPreviousValue = 62
    case accountLogonDenied = 63
    case cannotUseOldPassword = 64
    case invalidLoginAuthCode = 65
    case accountLogonDeniedNoMail = 66
    case hardwareNotCapableOfIPT = 67
    case iptInitError = 68
    case parentalControlRestricted = 69
    case facebookQueryError = 70
    case expiredLoginAuthCode = 71
    case ipLoginRestrictionFailed = 72
    case accountLockedDown = 73
    case accountLogonDeniedVerifiedEmailRequired = 74
    case noMatchingURL = 75
    case badResponse = 76
    case requirePasswordReEntry = 77
    case valueOutOfRange = 78
    case unexpectedError = 79
    case disabled = 80
    case invalidCEGSubmission = 81
    case restrictedDevice = 82
    case regionLocked = 83
    case rateLimitExceeded = 84
    case accountLoginDeniedNeedTwoFactor = 85
    case itemDeleted = 86
    case accountLoginDeniedThrottle = 87
    case twoFactorCodeMismatch = 88
    case twoFactorActivationCodeMismatch = 89
    case accountAssociatedToMultiplePartners = 90
    case notModified = 91
    case noMobileDevice = 92
    case timeNotSynced = 93
    case smsCodeFailed = 94
    case accountLimitExceeded = 95
    case accountActivityLimitExceeded = 96
    case phoneActivityLimitExceeded = 97
    case refundToWallet = 98
    case emailSendFailure = 99
    case notSettled = 100
    case needCaptcha = 101
    case gsltDenied = 102
    case gsOwnerDenied = 103
    case invalidItemType = 104
    case ipBanned = 105
    case gsltExpired = 106
    case insufficientFunds = 107
    case tooManyPending = 108
    case noSiteLicensesFound = 109
    case wgNetworkSendExceeded = 110
    case accountNotFriends = 111
    case limitedUserAccount = 112
    case cantRemoveItem = 113
    case accountDeleted = 114
    case existingUserCancelledLicense = 115
    case communityCooldown = 116
    case noLauncherSpecified = 117
    case mustAgreeToSSA = 118
    case launcherMigrated = 119
    case steamRealmMismatch = 120
    case invalidSignature = 121
    case parseFailure = 122
    case noVerifiedPhone = 123
    case insufficientBattery = 124
    case chargerRequired = 125
    case cachedCredentialInvalid = 126
    case phoneNumberIsVOIP = 127

    var isSuccess: Bool { self == .ok }

    static func parse(_ raw: Int32) -> SteamEResult {
        SteamEResult(rawValue: raw) ?? .fail
    }
}

enum SteamProtocolConstants {
    /// SteamKit `MsgClientLogon.CurrentProtocol`.
    static let currentProtocol: UInt32 = 65585
    /// `EOSType.Win11` so PICS returns Windows depots.
    static let windows11OSType: UInt32 = 20
    static let anonymousJobID: UInt64 = 0xFFFF_FFFF_FFFF_FFFF
}

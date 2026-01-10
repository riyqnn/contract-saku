// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

// Imports
import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol"; 


// Security guard agar fungsi tidak bisa di-hack via re-entrancy
abstract contract ReentrancyGuard {
    uint256 private constant _NOT_ENTERED = 1;
    uint256 private constant _ENTERED = 2;
    uint256 private _status;
    constructor() { _status = _NOT_ENTERED; }
    modifier nonReentrant() {
        require(_status != _ENTERED, "ReentrancyGuard: reentrant call");
        _status = _ENTERED;
        _;
        _status = _NOT_ENTERED;
    }
}

contract LockD is ReentrancyGuard {
    using ECDSA for bytes32;
    using MessageHashUtils for bytes32;
    // --- STATUS DEFINITION ---
    enum Status { ACTIVE, FROZEN, REDEEMING, CLAIMED, LIQUIDATED }

    // --- STRUCT (OPTIMIZED PACKING) ---
    // Total: 2 Slots (Hemat Gas)
    struct Pledge {
        // Slot 0
        address owner;           // 160 bit
        uint96 stakedAmount;     // 96 bit (Max value: ~7.9 * 10^28)
        
        // Slot 1
        uint40 startTime;        // 40 bit
        uint40 lastCheckIn;      // 40 bit
        uint32 sessionDuration;  // 32 bit
        uint8 targetDays;        // 8 bit
        uint8 completedDays;     // 8 bit
        Status status;           // 8 bit (Enum = uint8)
    }

    // --- STATE VARIABLES ---
    address public devWallet;
    address public signerWallet;
    uint256 public nextPledgeId;         // Counter ID Pledge
    
    mapping(uint256 => Pledge) public pledges;

    // --- CONSTANTS ---
    uint128 public constant MIN_STAKE = 0.0025 ether;
    uint192 public constant GRACE_PERIOD = 30 hours; // 24 jam + 6 jam toleransi
    uint192 public constant COOLDOWN = 20 hours; // Jarak antar check-in (biar gak spam)
    uint192 public constant MIN_SESSION_DURATION = 10 minutes;  // Memastikan user tidak mencurangi durasi
    uint192 public constant MAX_SESSION_DURATION = 12 hours; 

    // --- EVENTS (Untuk Frontend) ---
    event PledgeCreated(uint256 indexed pledgeId, address indexed owner, uint256 amount);
    event CheckedIn(uint256 indexed pledgeId, uint256 completedDays);
    event PledgeFrozen(uint256 indexed pledgeId, string reason);
    event RedemptionStarted(uint256 indexed pledgeId);
    event PledgeClaimed(uint256 indexed pledgeId, uint256 amountReturned);
    event PledgeLiquidated(uint256 indexed pledgeId, uint256 amountToDev);

    constructor(address _devWallet, address _signerWallet) {
        devWallet = _devWallet;
        signerWallet = _signerWallet;
    }

    // 1. CREATE PLEDGE
    function createPledge(uint8 _targetDays, uint32 _sessionDuration) external payable nonReentrant {
        require(msg.value >= MIN_STAKE, "Stake too low");
        // Validasi target sesuai dengan yang ditentukan
        require(_targetDays == 1 || _targetDays == 3 || _targetDays == 7, "Invalid duration");
        // Validasi durasi 1 sesi
        require(_sessionDuration >= MIN_SESSION_DURATION, "Session too short (min 10 min)");
        require(_sessionDuration <= MAX_SESSION_DURATION, "Session too long (max 12 hours)");

        // Simpan Data (Optimized Struct)
        pledges[nextPledgeId] = Pledge({
            owner: msg.sender,
            stakedAmount: uint96(msg.value),
            startTime: uint40(block.timestamp),
            lastCheckIn: uint40(0),
            sessionDuration: _sessionDuration,
            targetDays: _targetDays,
            completedDays: 0,
            status: Status.ACTIVE
        });

        emit PledgeCreated(nextPledgeId, msg.sender, msg.value);
        nextPledgeId++;
    }

    // 2. CHECK-IN (Action Utama)
    function checkIn(uint256 _pledgeId, bytes calldata signature) external nonReentrant {
        Pledge storage p = pledges[_pledgeId];
        require(msg.sender == p.owner, "Not owner");
        require(p.status == Status.ACTIVE || p.status == Status.REDEEMING, "Invalid status");

        // Verifikasi Signature
        bytes32 message = keccak256(abi.encode(
            _pledgeId,
            msg.sender,
            address(this),
            p.completedDays,
            p.status
        ));

        // Change to Ethsingnedmessage format
        bytes32 ethSignedMessageHash = message.toEthSignedMessageHash();
        // Recover the signer from the signature
        address recoveredSigner = ethSignedMessageHash.recover(signature);
        // Check is it a valid signers
        require(recoveredSigner == signerWallet, "Invalid signature/Cheating detected");

        // --- FIRST CASE: CHECK-IN PERTAMA KALI ---
        if (p.lastCheckIn == 0) {
            // Untuk check-in pertama, tidak ada cooldown & grace period
            p.lastCheckIn = uint40(block.timestamp);
            p.completedDays = 1;  // Langsung count sebagai hari pertama
            emit CheckedIn(_pledgeId, 1);
            return;
        }

        // LOGIC: SUDDEN DEATH (Cek Keterlambatan)
        // Jika check-in terakhir sudah lewat batas toleransi (30 jam)
        if (block.timestamp > uint256(p.lastCheckIn) + GRACE_PERIOD) {
            if (p.status == Status.ACTIVE) {
                p.status = Status.FROZEN; // Gagal fase normal -> BEKU
                emit PledgeFrozen(_pledgeId, "Missed deadline (Active)");
            } else {
                p.status = Status.LIQUIDATED; // Gagal fase redemption -> HANGUS
                _liquidateInternal(_pledgeId); // Panggil fungsi likuidasi
            }
            return; // Stop eksekusi
        }

        // LOGIC: COOLDOWN (Cek Kecepatan)
        // Mencegah user check-in 2x dalam sehari
        require(block.timestamp >= uint256(p.lastCheckIn) + COOLDOWN, "Come back later");

        // --- VALIDASI SUKSES ---
        p.lastCheckIn = uint40(block.timestamp);
        p.completedDays++;
        
        emit CheckedIn(_pledgeId, p.completedDays);
    }

    // 3. REDEMPTION (Kesempatan Kedua)
    function startRedemption(uint256 _pledgeId) external {
        Pledge storage p = pledges[_pledgeId];
        require(msg.sender == p.owner, "Not owner");
        require(p.status == Status.FROZEN, "Must be frozen to redeem");

        // Reset logika untuk redemption
        p.status = Status.REDEEMING;
        p.targetDays = 3;  // Fix 3 hari
        p.completedDays = 0; // Reset progress
        p.lastCheckIn = uint40(block.timestamp - 1 days); // Bisa langsung start

        emit RedemptionStarted(_pledgeId);
    }

    // 4. CLAIM / WITHDRAW (Menang)
    function claimPledge(uint256 _pledgeId) external nonReentrant {
        Pledge storage p = pledges[_pledgeId];
        require(msg.sender == p.owner, "Not owner");
        require(p.status == Status.ACTIVE || p.status == Status.REDEEMING, "Invalid status");
        require(p.completedDays >= p.targetDays, "Target not reached");

        uint256 refundAmount = uint256(p.stakedAmount);
        uint256 fee = 0;

        // Logic Potongan Jika dari Redemption
        if (p.status == Status.REDEEMING) {
            fee = (refundAmount * 20) / 100; // 20% Fee
            refundAmount = refundAmount - fee;
        }

        p.status = Status.CLAIMED;

        // Transfer ke User
        (bool success, ) = payable(msg.sender).call{value: refundAmount}("");
        require(success, "Transfer to user failed");
        
        // Transfer Fee ke Dev (Jika ada)
        if (fee > 0) {
            (bool successDev, ) = payable(devWallet).call{value: fee}("");
            require(successDev, "Transfer to dev failed");
        }

        emit PledgeClaimed(_pledgeId, refundAmount);
    }

    // 5. LIQUIDATE (Kalah Total)
    // Bisa dipanggil siapa saja jika user sudah menyerah/kabur (Logic Publik)
    function liquidateAbandonedPledge(uint256 _pledgeId) external nonReentrant {
        Pledge storage p = pledges[_pledgeId];
        require(p.status != Status.CLAIMED && p.status != Status.LIQUIDATED, "Already settled");

        // Cek apakah sudah sangat telat (misal 48 jam gak ada kabar)
        bool isAbandoned = block.timestamp > uint256(p.lastCheckIn) + 48 hours;
        
        if (isAbandoned) {
            p.status = Status.LIQUIDATED;
            _liquidateInternal(_pledgeId);
        } else {
            revert("Not abandonend yet");
        }
    }

    // Helper Internal untuk transfer ke Dev
    function _liquidateInternal(uint256 _pledgeId) internal {
        Pledge storage p = pledges[_pledgeId];
        uint256 amount = uint256(p.stakedAmount);
        
        // Uang hangus 100% lari ke Dev Wallet
        (bool success, ) = payable(devWallet).call{value: amount}("");
        require(success, "Transfer failed");
        
        emit PledgeLiquidated(_pledgeId, amount);
    }
}
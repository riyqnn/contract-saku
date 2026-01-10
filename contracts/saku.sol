// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.20;
 
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
 
/// @title Saku Registry
/// @notice Phone number hash to wallet address registry with IDRX transfer
contract SakuRegistry {
    IERC20 public idrxToken;
    
    mapping(bytes32 => address) public phoneToAccount;
    
    event Registered(bytes32 indexed phoneHash, address account);
    event Transferred(bytes32 indexed receiverHash, address sender, uint256 amount);
    event UpdatedRegistration(bytes32 indexed phoneHash, address oldAccount, address newAccount);
    
    /// @notice Constructor to set IDRX token address
    /// @param _idrxAddress Address of the TestIDRX token contract
    constructor(address _idrxAddress) {
        require(_idrxAddress != address(0), "Invalid IDRX address");
        idrxToken = IERC20(_idrxAddress);
    }
    
    /// @notice Check if phone hash is already registered
    /// @param phoneHash Hashed phone number
    /// @return bool True if registered, false otherwise
    function isRegistered(bytes32 phoneHash) external view returns (bool) {
        return phoneToAccount[phoneHash] != address(0);
    }
    
    /// @notice Register phone hash to caller's wallet address
    /// @param phoneHash Hashed phone number to register
    function register(bytes32 phoneHash) external {
        require(phoneToAccount[phoneHash] == address(0), "Phone hash already registered");
        phoneToAccount[phoneHash] = msg.sender;
        emit Registered(phoneHash, msg.sender);
    }
    
    /// @notice Login - verify phone hash matches caller's address
    /// @param phoneHash Hashed phone number
    /// @return address Wallet address associated with phone hash
    function login(bytes32 phoneHash) external view returns (address) {
        address account = phoneToAccount[phoneHash];
        require(account != address(0), "Phone not registered, please register first");
        require(account == msg.sender, "Wrong wallet for this phone number");
        return account;
    }
    
    /// @notice Get wallet address from phone hash
    /// @param phoneHash Hashed phone number
    /// @return address Wallet address associated with phone hash
    function getAccount(bytes32 phoneHash) external view returns (address) {
        address account = phoneToAccount[phoneHash];
        require(account != address(0), "No account registered for this phone hash");
        return account;
    }
    
    /// @notice Transfer IDRX to recipient using their phone hash
    /// @param receiverHash Hashed phone number of recipient
    /// @param amount Amount of IDRX to transfer (in base units, 6 decimals)
    function transferIDRX(bytes32 receiverHash, uint256 amount) external {
        address receiver = phoneToAccount[receiverHash];
        require(receiver != address(0), "Receiver not registered");
        require(amount > 0, "Amount must be greater than 0");
        
        // User must have approved SakuRegistry to spend their IDRX
        require(idrxToken.transferFrom(msg.sender, receiver, amount), "IDRX transfer failed");
        
        emit Transferred(receiverHash, msg.sender, amount);
    }
    
    /// @notice Update wallet address for existing phone hash
    /// @param phoneHash Hashed phone number
    /// @param newAccount New wallet address to associate
    function updateRegistration(bytes32 phoneHash, address newAccount) external {
        require(phoneToAccount[phoneHash] == msg.sender, "Not owner of this phone hash");
        require(newAccount != address(0), "Invalid new address");
        
        address oldAccount = msg.sender;
        phoneToAccount[phoneHash] = newAccount;
        
        emit UpdatedRegistration(phoneHash, oldAccount, newAccount);
    }
}
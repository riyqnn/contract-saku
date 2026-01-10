// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
 
/// @title Test IDRX Token (6 decimals)
/// @notice Mock IDRX token for testing purposes
contract TestIDRX {
    string public name = "Test IDRX";
    string public symbol = "IDRX";
    uint8 public decimals = 6;
    uint256 public totalSupply;
    address public admin;
    
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    
    event Transfer(address indexed from, address indexed to, uint256 amount);
    event Approval(address indexed owner, address indexed spender, uint256 amount);
    event Faucet(address indexed to, uint256 amount);
    
    modifier onlyAdmin() {
        require(msg.sender == admin, "Only admin can call this");
        _;
    }
    
    constructor(uint256 initialSupply) {
        admin = msg.sender;
        _mint(msg.sender, initialSupply);
    }
    
    function _mint(address to, uint256 amount) internal {
        balanceOf[to] += amount;
        totalSupply += amount;
        emit Transfer(address(0), to, amount);
    }
    
    /// @notice Faucet function - only admin can mint new tokens
    /// @param to Address to receive minted tokens
    /// @param amount Amount of tokens to mint (in base units, 6 decimals)
    function faucet(address to, uint256 amount) external onlyAdmin {
        _mint(to, amount);
        emit Faucet(to, amount);
    }
    
    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }
    
    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }
    
    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        require(allowed >= amount, "Insufficient allowance");
        allowance[from][msg.sender] = allowed - amount;
        _transfer(from, to, amount);
        return true;
    }
    
    function _transfer(address from, address to, uint256 amount) internal {
        require(balanceOf[from] >= amount, "Insufficient balance");
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
    }
}
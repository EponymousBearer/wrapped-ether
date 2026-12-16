// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title WETH (Wrapped Ether)
/// @notice ETH ko ERC-20 token mein wrap karta hai (lapet deta hai): 1 ETH jama karo → 1 WETH milta hai.
/// @dev WETH9 jaisa design, scratch se likha hua. Har WETH ke peeche contract mein 1 ETH para hai.
contract WETH {
    // ---------------------------------------------------------------
    // Token ki pehchaan (ERC-20 metadata)
    // ---------------------------------------------------------------

    string public constant name = "Wrapped Ether";
    string public constant symbol = "WETH";
    uint8 public constant decimals = 18; // ETH ki tarah 18 decimals

    // ---------------------------------------------------------------
    // Storage
    // ---------------------------------------------------------------

    mapping(address => uint256) public balanceOf; // kis ke paas kitne WETH
    mapping(address => mapping(address => uint256)) public allowance; // owner => spender => kitna kharch kar sakta hai

    // ---------------------------------------------------------------
    // Events
    // ---------------------------------------------------------------

    event Deposit(address indexed account, uint256 amount); // ETH aaya, WETH bana
    event Withdrawal(address indexed account, uint256 amount); // WETH jala, ETH gaya
    event Transfer(address indexed from, address indexed to, uint256 amount);
    event Approval(address indexed owner, address indexed spender, uint256 amount);

    // ---------------------------------------------------------------
    // Errors
    // ---------------------------------------------------------------

    error InsufficientBalance(uint256 available, uint256 required);
    error InsufficientAllowance(uint256 available, uint256 required);
    error ZeroAddress();
    error EthTransferFailed();

    // ---------------------------------------------------------------
    // Wrap / Unwrap
    // ---------------------------------------------------------------

    /// @notice ETH bhejo, utne hi WETH mil jayenge (1:1).
    function deposit() public payable {
        balanceOf[msg.sender] += msg.value; // mint: naya WETH bana
        emit Deposit(msg.sender, msg.value);
        emit Transfer(address(0), msg.sender, msg.value); // ERC-20 convention: mint = zero address se transfer
    }

    /// @notice Seedha ETH bhejne pe bhi deposit ho jaye.
    receive() external payable {
        deposit();
    }

    /// @notice WETH jalao, utna hi ETH wapas lo.
    function withdraw(uint256 amount) external {
        // 1. CHECKS: itna balance hai?
        uint256 bal = balanceOf[msg.sender];
        if (bal < amount) revert InsufficientBalance(bal, amount);

        // 2. EFFECTS: pehle balance kam karo (burn)
        balanceOf[msg.sender] = bal - amount;
        emit Withdrawal(msg.sender, amount);
        emit Transfer(msg.sender, address(0), amount);

        // 3. INTERACTIONS: sab se aakhir mein ETH bhejo
        (bool ok,) = payable(msg.sender).call{value: amount}("");
        if (!ok) revert EthTransferFailed();
    }

    // ---------------------------------------------------------------
    // ERC-20 functions
    // ---------------------------------------------------------------

    /// @notice Kul WETH = contract mein para hua kul ETH (1:1 backing).
    function totalSupply() external view returns (uint256) {
        return address(this).balance;
    }

    /// @notice Apne WETH kisi aur ko bhejo.
    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    /// @notice Kisi (spender) ko ijazat do ke woh tumhare itne WETH kharch kar sake.
    function approve(address spender, uint256 amount) external returns (bool) {
        if (spender == address(0)) revert ZeroAddress();
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    /// @notice Spender (jaise Uniswap) tumhari ijazat se tumhare WETH aage bhejta hai.
    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        // max uint = "unlimited approval", us ko kam nahi karte
        if (allowed != type(uint256).max) {
            if (allowed < amount) revert InsufficientAllowance(allowed, amount);
            allowance[from][msg.sender] = allowed - amount;
        }
        _transfer(from, to, amount);
        return true;
    }

    // ---------------------------------------------------------------
    // Internal
    // ---------------------------------------------------------------

    // Asal balance badalne ka kaam yahan hota hai
    function _transfer(address from, address to, uint256 amount) internal {
        if (to == address(0)) revert ZeroAddress(); // zero address ko bhejna = token gum (withdraw use karo)
        uint256 bal = balanceOf[from];
        if (bal < amount) revert InsufficientBalance(bal, amount);

        balanceOf[from] = bal - amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
    }
}

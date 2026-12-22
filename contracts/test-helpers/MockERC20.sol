// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @dev 6-decimal mock USDC with a blocklist toggle. Transfers (not mints) between
///      nonzero accounts revert if either side is blocked. With `returnFalseOnBlock`,
///      `transfer` returns false instead of reverting for a blocked party.
contract MockERC20 is ERC20 {
    uint8 private immutable _dec;
    mapping(address => bool) public blocked;
    bool public returnFalseOnBlock;

    error Blocked(address account);

    constructor(string memory name_, string memory symbol_, uint8 dec_) ERC20(name_, symbol_) {
        _dec = dec_;
    }

    function decimals() public view override returns (uint8) {
        return _dec;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function setBlocked(address account, bool isBlocked) external {
        blocked[account] = isBlocked;
    }

    function setReturnFalseOnBlock(bool v) external {
        returnFalseOnBlock = v;
    }

    function transfer(address to, uint256 value) public override returns (bool) {
        if (returnFalseOnBlock && (blocked[msg.sender] || blocked[to])) return false;
        return super.transfer(to, value);
    }

    function _update(address from, address to, uint256 value) internal virtual override {
        if (from != address(0) && to != address(0)) {
            if (blocked[from]) revert Blocked(from);
            if (blocked[to]) revert Blocked(to);
        }
        super._update(from, to, value);
    }
}

/// @dev 6-decimal mock that burns `feeBps` of every transfer (fee-on-transfer token).
contract FeeOnTransferERC20 is ERC20 {
    uint256 public feeBps;

    constructor(uint256 feeBps_) ERC20("Fee USDC", "fUSDC") {
        feeBps = feeBps_;
    }

    function decimals() public pure override returns (uint8) {
        return 6;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function _update(address from, address to, uint256 value) internal override {
        if (from != address(0) && to != address(0)) {
            uint256 fee = (value * feeBps) / 10_000;
            if (fee > 0) {
                super._update(from, address(0), fee);
                value -= fee;
            }
        }
        super._update(from, to, value);
    }
}

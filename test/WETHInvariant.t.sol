// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {WETH} from "../src/WETH.sol";

/// @notice Handler: Foundry isi ke functions random order mein call karta hai.
/// Har function inputs ko "sahi range" mein laata hai taake calls zyada tar kamyab hon.
contract WETHHandler is Test {
    WETH public weth;
    address[] public actors;

    // Ghost variables: test ka apna hisaab-kitaab
    uint256 public ghostDeposited;
    uint256 public ghostWithdrawn;

    constructor(WETH _weth) {
        weth = _weth;
        actors.push(makeAddr("actor1"));
        actors.push(makeAddr("actor2"));
        actors.push(makeAddr("actor3"));
    }

    function actorCount() external view returns (uint256) {
        return actors.length;
    }

    function _actor(uint256 seed) internal view returns (address) {
        return actors[seed % actors.length];
    }

    function deposit(uint256 actorSeed, uint256 amount) external {
        address actor = _actor(actorSeed);
        amount = bound(amount, 0, 100 ether);
        vm.deal(actor, actor.balance + amount);
        vm.prank(actor);
        weth.deposit{value: amount}();
        ghostDeposited += amount;
    }

    function withdraw(uint256 actorSeed, uint256 amount) external {
        address actor = _actor(actorSeed);
        amount = bound(amount, 0, weth.balanceOf(actor)); // sirf jitna hai utna
        vm.prank(actor);
        weth.withdraw(amount);
        ghostWithdrawn += amount;
    }

    function transfer(uint256 fromSeed, uint256 toSeed, uint256 amount) external {
        address from = _actor(fromSeed);
        address to = _actor(toSeed);
        amount = bound(amount, 0, weth.balanceOf(from));
        vm.prank(from);
        weth.transfer(to, amount);
    }
}

contract WETHInvariantTest is Test {
    WETH internal weth;
    WETHHandler internal handler;

    function setUp() public {
        weth = new WETH();
        handler = new WETHHandler(weth);
        targetContract(address(handler)); // fuzzer sirf handler ke functions chalaye
    }

    /// @notice Sab se important: har WETH ke peeche 1 ETH.
    function invariant_TotalSupplyEqualsEthBalance() public view {
        assertEq(weth.totalSupply(), address(weth).balance);
    }

    /// @notice Sab users ke balances ka total = contract ka ETH (koi WETH hawa se nahi bana).
    function invariant_SumOfBalancesEqualsEthBalance() public view {
        uint256 sum;
        for (uint256 i = 0; i < handler.actorCount(); i++) {
            sum += weth.balanceOf(handler.actors(i));
        }
        assertEq(sum, address(weth).balance);
    }

    /// @notice Contract ka ETH = jitna aaya - jitna gaya.
    function invariant_GhostAccounting() public view {
        assertEq(address(weth).balance, handler.ghostDeposited() - handler.ghostWithdrawn());
    }
}

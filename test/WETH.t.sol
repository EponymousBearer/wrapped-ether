// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {WETH} from "../src/WETH.sol";
import {DeployWETH} from "../script/DeployWETH.s.sol";

// Aisa contract jo ETH receive nahi kar sakta (withdraw fail hona chahiye)
contract NoReceive {
    function depositInto(WETH weth) external payable {
        weth.deposit{value: msg.value}();
    }

    function withdrawFrom(WETH weth, uint256 amount) external {
        weth.withdraw(amount);
    }
}

contract WETHTest is Test {
    WETH internal weth;

    address internal ali = makeAddr("ali");
    address internal sara = makeAddr("sara");
    address internal dex = makeAddr("dex"); // jaise Uniswap router

    event Deposit(address indexed account, uint256 amount);
    event Withdrawal(address indexed account, uint256 amount);
    event Transfer(address indexed from, address indexed to, uint256 amount);
    event Approval(address indexed owner, address indexed spender, uint256 amount);

    function setUp() public {
        weth = new WETH();
        vm.deal(ali, 100 ether);
        vm.deal(sara, 100 ether);
    }

    // ------------------------------------------------ metadata

    function test_Metadata() public view {
        assertEq(weth.name(), "Wrapped Ether");
        assertEq(weth.symbol(), "WETH");
        assertEq(weth.decimals(), 18);
        assertEq(weth.totalSupply(), 0);
    }

    // ------------------------------------------------ deposit / receive

    function test_DepositMintsOneToOne() public {
        vm.prank(ali);
        weth.deposit{value: 2 ether}();

        assertEq(weth.balanceOf(ali), 2 ether);
        assertEq(weth.totalSupply(), 2 ether);
        assertEq(address(weth).balance, 2 ether);
        assertEq(ali.balance, 98 ether);
    }

    function test_DepositEmitsEvents() public {
        vm.expectEmit(true, false, false, true, address(weth));
        emit Deposit(ali, 1 ether);
        vm.expectEmit(true, true, false, true, address(weth));
        emit Transfer(address(0), ali, 1 ether);
        vm.prank(ali);
        weth.deposit{value: 1 ether}();
    }

    function test_ReceiveCallsDeposit() public {
        vm.prank(ali);
        (bool ok,) = address(weth).call{value: 3 ether}(""); // seedha ETH bheja
        assertTrue(ok);
        assertEq(weth.balanceOf(ali), 3 ether);
        assertEq(weth.totalSupply(), 3 ether);
    }

    function test_DepositZeroIsHarmless() public {
        vm.prank(ali);
        weth.deposit{value: 0}();
        assertEq(weth.balanceOf(ali), 0);
    }

    // ------------------------------------------------ withdraw

    function test_WithdrawBurnsAndSendsEth() public {
        vm.startPrank(ali);
        weth.deposit{value: 5 ether}();
        weth.withdraw(2 ether);
        vm.stopPrank();

        assertEq(weth.balanceOf(ali), 3 ether);
        assertEq(weth.totalSupply(), 3 ether);
        assertEq(ali.balance, 97 ether); // 100 - 5 + 2
    }

    function test_WithdrawEmitsEvents() public {
        vm.startPrank(ali);
        weth.deposit{value: 1 ether}();
        vm.expectEmit(true, false, false, true, address(weth));
        emit Withdrawal(ali, 1 ether);
        vm.expectEmit(true, true, false, true, address(weth));
        emit Transfer(ali, address(0), 1 ether);
        weth.withdraw(1 ether);
        vm.stopPrank();
    }

    function test_RevertWhen_WithdrawMoreThanBalance() public {
        vm.startPrank(ali);
        weth.deposit{value: 1 ether}();
        vm.expectRevert(abi.encodeWithSelector(WETH.InsufficientBalance.selector, 1 ether, 2 ether));
        weth.withdraw(2 ether);
        vm.stopPrank();
    }

    function test_RevertWhen_ReceiverRejectsEth() public {
        NoReceive c = new NoReceive();
        c.depositInto{value: 1 ether}(weth);
        vm.expectRevert(WETH.EthTransferFailed.selector);
        c.withdrawFrom(weth, 1 ether);
        assertEq(weth.balanceOf(address(c)), 1 ether); // revert → balance wapas
    }

    // ------------------------------------------------ transfer

    function test_Transfer() public {
        vm.startPrank(ali);
        weth.deposit{value: 3 ether}();
        vm.expectEmit(true, true, false, true, address(weth));
        emit Transfer(ali, sara, 1 ether);
        assertTrue(weth.transfer(sara, 1 ether));
        vm.stopPrank();

        assertEq(weth.balanceOf(ali), 2 ether);
        assertEq(weth.balanceOf(sara), 1 ether);
        assertEq(weth.totalSupply(), 3 ether); // transfer se supply nahi badalti
    }

    function test_SaraCanUnwrapReceivedWeth() public {
        vm.prank(ali);
        weth.deposit{value: 1 ether}();
        vm.prank(ali);
        weth.transfer(sara, 1 ether);

        vm.prank(sara);
        weth.withdraw(1 ether); // ali ka ETH, ab sara ke paas
        assertEq(sara.balance, 101 ether);
    }

    function test_RevertWhen_TransferMoreThanBalance() public {
        vm.prank(ali);
        vm.expectRevert(abi.encodeWithSelector(WETH.InsufficientBalance.selector, 0, 1 ether));
        weth.transfer(sara, 1 ether);
    }

    function test_RevertWhen_TransferToZeroAddress() public {
        vm.startPrank(ali);
        weth.deposit{value: 1 ether}();
        vm.expectRevert(WETH.ZeroAddress.selector);
        weth.transfer(address(0), 1 ether);
        vm.stopPrank();
    }

    // ------------------------------------------------ approve / transferFrom

    function test_Approve() public {
        vm.expectEmit(true, true, false, true, address(weth));
        emit Approval(ali, dex, 5 ether);
        vm.prank(ali);
        assertTrue(weth.approve(dex, 5 ether));
        assertEq(weth.allowance(ali, dex), 5 ether);
    }

    function test_RevertWhen_ApproveZeroAddress() public {
        vm.prank(ali);
        vm.expectRevert(WETH.ZeroAddress.selector);
        weth.approve(address(0), 1 ether);
    }

    function test_TransferFromUsesAllowance() public {
        vm.startPrank(ali);
        weth.deposit{value: 5 ether}();
        weth.approve(dex, 3 ether);
        vm.stopPrank();

        vm.prank(dex);
        assertTrue(weth.transferFrom(ali, sara, 2 ether));

        assertEq(weth.balanceOf(ali), 3 ether);
        assertEq(weth.balanceOf(sara), 2 ether);
        assertEq(weth.allowance(ali, dex), 1 ether); // 3 - 2
    }

    function test_InfiniteApprovalIsNotReduced() public {
        vm.startPrank(ali);
        weth.deposit{value: 5 ether}();
        weth.approve(dex, type(uint256).max);
        vm.stopPrank();

        vm.prank(dex);
        weth.transferFrom(ali, sara, 2 ether);
        assertEq(weth.allowance(ali, dex), type(uint256).max);
    }

    function test_RevertWhen_TransferFromWithoutAllowance() public {
        vm.prank(ali);
        weth.deposit{value: 5 ether}();

        vm.prank(dex);
        vm.expectRevert(abi.encodeWithSelector(WETH.InsufficientAllowance.selector, 0, 1 ether));
        weth.transferFrom(ali, sara, 1 ether);
    }

    function test_RevertWhen_TransferFromMoreThanBalance() public {
        vm.startPrank(ali);
        weth.deposit{value: 1 ether}();
        weth.approve(dex, 10 ether);
        vm.stopPrank();

        vm.prank(dex);
        vm.expectRevert(abi.encodeWithSelector(WETH.InsufficientBalance.selector, 1 ether, 2 ether));
        weth.transferFrom(ali, sara, 2 ether);
    }

    // ------------------------------------------------ fuzz

    function testFuzz_DepositThenWithdraw(uint96 depositAmount, uint96 withdrawAmount) public {
        vm.assume(withdrawAmount <= depositAmount);
        address user = makeAddr("fuzzUser");
        vm.deal(user, depositAmount);

        vm.startPrank(user);
        weth.deposit{value: depositAmount}();
        weth.withdraw(withdrawAmount);
        vm.stopPrank();

        assertEq(weth.balanceOf(user), uint256(depositAmount) - withdrawAmount);
        assertEq(user.balance, withdrawAmount);
        assertEq(weth.totalSupply(), address(weth).balance);
    }

    function testFuzz_WithdrawMoreAlwaysReverts(uint96 depositAmount, uint96 extra) public {
        vm.assume(extra > 0);
        vm.deal(ali, depositAmount);
        vm.startPrank(ali);
        weth.deposit{value: depositAmount}();
        uint256 tooMuch = uint256(depositAmount) + extra;
        vm.expectRevert(abi.encodeWithSelector(WETH.InsufficientBalance.selector, depositAmount, tooMuch));
        weth.withdraw(tooMuch);
        vm.stopPrank();
    }

    // ------------------------------------------------ deploy script

    function test_DeployScript() public {
        DeployWETH deployer = new DeployWETH();
        WETH deployed = deployer.run();
        assertEq(deployed.symbol(), "WETH");
        assertEq(deployed.totalSupply(), 0);
    }
}

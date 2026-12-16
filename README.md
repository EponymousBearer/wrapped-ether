# Assignment 17: Wrapped Ether (WETH)

**Course:** Saylani Mass IT Training. Blockchain & Smart Contract Development
**Topic:** Wrapped Ether, ERC-20, 1:1 backing, invariant testing
**Tooling:** Solidity ^0.8.24 · Foundry

**ETH is not an ERC-20 token.** ETH is the native currency of Ethereum: balances live in the
account state itself and are moved with `msg.value` / `call{value: ...}`, not with
`transfer` / `approve` / `transferFrom`. DeFi protocols (Uniswap, Aave, ...) are written against the
ERC-20 interface, so they would need separate code paths for ETH.

**WETH** solves this by *wrapping* ETH into an ERC-20 token:

- `deposit()` (or plain ETH sent to the contract) locks ETH and **mints the same amount of WETH** (1:1).
- `withdraw(amount)` **burns WETH and sends back the same amount of ETH**.
- Every WETH in existence is backed by exactly 1 ETH held by the contract, so
  `totalSupply() == address(this).balance`.

This is a from-scratch, WETH9-style contract (no OpenZeppelin), kept small and readable.

- Full theory notes and a line-by-line code walkthrough (Roman Urdu): [NOTES.md](NOTES.md)


<!-- sepolia-deployment:start -->

## Sepolia Testnet Deployment (verified on Etherscan)

Deployed with Foundry (`forge script ... --broadcast --verify`) by `0xE4A1B4F4b145eaaE81AAf90211e35A60c1A1d7D4`. Chain ID 11155111.

| Script | Contract | Address (verified source) | Tx |
|---|---|---|---|
| `DeployWETH.s.sol` | WETH | [`0x17d206ccf09beca15bd5c3af6e96be59731c901d`](https://sepolia.etherscan.io/address/0x17d206ccf09beca15bd5c3af6e96be59731c901d#code) | [`0x87a8b608…`](https://sepolia.etherscan.io/tx/0x87a8b60874fd3ed4cb4e60319516eac5d1e6339386065e2f4c1043bb79a1a2b3) |

<!-- sepolia-deployment:end -->

---

## 1. Project structure

```
17-wrapped-ether/
├── src/WETH.sol                 The Wrapped Ether token (ERC-20 + deposit/withdraw)
├── script/DeployWETH.s.sol      Deployment script
├── test/
│   ├── WETH.t.sol               Unit + fuzz tests, deploy-script test
│   └── WETHInvariant.t.sol      Handler-based invariant tests (random deposit/withdraw/transfer)
├── foundry.toml                 [invariant] runs = 64, depth = 32
└── NOTES.md                     Study notes (Roman Urdu)
```

## 2. How to run

```bash
git clone --recursive <this-repo>
cd 17-wrapped-ether
forge build
forge test -vv

# local deployment (in another terminal: anvil)
forge script script/DeployWETH.s.sol --rpc-url http://127.0.0.1:8545 --broadcast --private-key <anvil-key>
```

## 3. Contract functions

| Function | Type | Description |
|---|---|---|
| `name()`, `symbol()`, `decimals()` | view (constants) | `"Wrapped Ether"`, `"WETH"`, `18` |
| `deposit()` | payable | Mints `msg.value` WETH to the caller. Emits `Deposit` + `Transfer(0, user, amount)` |
| `receive()` | payable | Plain ETH transfers call `deposit()` |
| `withdraw(amount)` | | Burns `amount` WETH and sends `amount` ETH (checks-effects-interactions). Emits `Withdrawal` + `Transfer(user, 0, amount)` |
| `totalSupply()` | view | Returns `address(this).balance` |
| `balanceOf(account)` | view | WETH balance |
| `transfer(to, amount)` | | Standard ERC-20 transfer |
| `approve(spender, amount)` | | Sets allowance. Emits `Approval` |
| `allowance(owner, spender)` | view | Remaining allowance |
| `transferFrom(from, to, amount)` | | Spends allowance (an allowance of `type(uint256).max` is treated as unlimited and not reduced) |

Custom errors: `InsufficientBalance(available, required)`, `InsufficientAllowance(available, required)`,
`ZeroAddress()`, `EthTransferFailed()`.

## 4. Concepts → where in code

| Concept | Where |
|---|---|
| Why ETH is not ERC-20 | ETH moves with `msg.value` / `call{value}`; WETH exposes `transfer`/`approve`/`transferFrom` |
| 1:1 backing | `deposit()` mints exactly `msg.value`; `withdraw()` burns then sends exactly `amount` |
| `totalSupply == ETH balance` | `totalSupply()` returns `address(this).balance`; checked by invariant tests |
| Mint / burn as `Transfer` from/to zero | `emit Transfer(address(0), ...)` in `deposit`, `emit Transfer(..., address(0), ...)` in `withdraw` |
| `receive()` | Plain ETH sent to the contract is wrapped automatically |
| Checks-Effects-Interactions | `withdraw()`: check balance → reduce balance → send ETH last |
| Safe ETH transfer | `call{value: amount}("")` + `EthTransferFailed` |
| ERC-20 allowance pattern | `approve` / `allowance` / `transferFrom` (nested mapping) |
| Infinite approval | `transferFrom` skips the decrease when allowance is `type(uint256).max` |
| Fuzz testing | `testFuzz_DepositThenWithdraw`, `testFuzz_WithdrawMoreAlwaysReverts` |
| Invariant testing (handler) | `WETHHandler` + `invariant_*` functions in `test/WETHInvariant.t.sol` |
| DeFi composability | Any ERC-20-only protocol (e.g. Uniswap pools use WETH, not raw ETH) can hold WETH |

## 5. Test results

`forge test` (22 unit/fuzz tests + 1 invariant suite with 3 invariants; 64 runs × depth 32 = 2048 random calls):

```
Ran 22 tests for test/WETH.t.sol:WETHTest
[PASS] testFuzz_DepositThenWithdraw(uint96,uint96) (runs: 256, μ: 118868, ~: 119593)
[PASS] testFuzz_WithdrawMoreAlwaysReverts(uint96,uint96) (runs: 256, μ: 92456, ~: 92971)
[PASS] test_Approve() (gas: 68005)
[PASS] test_DeployScript() (gas: 2114298)
[PASS] test_DepositEmitsEvents() (gas: 70585)
[PASS] test_DepositMintsOneToOne() (gas: 80975)
[PASS] test_DepositZeroIsHarmless() (gas: 41573)
[PASS] test_InfiniteApprovalIsNotReduced() (gas: 178818)
[PASS] test_Metadata() (gas: 32250)
[PASS] test_ReceiveCallsDeposit() (gas: 73666)
[PASS] test_RevertWhen_ApproveZeroAddress() (gas: 33587)
[PASS] test_RevertWhen_ReceiverRejectsEth() (gas: 348643)
[PASS] test_RevertWhen_TransferFromMoreThanBalance() (gas: 151487)
[PASS] test_RevertWhen_TransferFromWithoutAllowance() (gas: 97651)
[PASS] test_RevertWhen_TransferMoreThanBalance() (gas: 39641)
[PASS] test_RevertWhen_TransferToZeroAddress() (gas: 89287)
[PASS] test_RevertWhen_WithdrawMoreThanBalance() (gas: 91287)
[PASS] test_SaraCanUnwrapReceivedWeth() (gas: 150512)
[PASS] test_Transfer() (gas: 143604)
[PASS] test_TransferFromUsesAllowance() (gas: 204683)
[PASS] test_WithdrawBurnsAndSendsEth() (gas: 117537)
[PASS] test_WithdrawEmitsEvents() (gas: 104715)
Suite result: ok. 22 passed; 0 failed; 0 skipped; finished in 26.67ms (55.73ms CPU time)

Ran 1 test for test/WETHInvariant.t.sol:WETHInvariantTest
[PASS]
WETHInvariantTest invariants:
[PASS] invariant_GhostAccounting
[PASS] invariant_SumOfBalancesEqualsEthBalance
[PASS] invariant_TotalSupplyEqualsEthBalance
 WETHInvariantTest invariants (runs: 64, calls: 2048, reverts: 0)

╭-------------+----------+-------+---------+----------╮
| Contract    | Selector | Calls | Reverts | Discards |
+=====================================================+
| WETHHandler | deposit  | 703   | 0       | 0        |
|-------------+----------+-------+---------+----------|
| WETHHandler | transfer | 686   | 0       | 0        |
|-------------+----------+-------+---------+----------|
| WETHHandler | withdraw | 659   | 0       | 0        |
╰-------------+----------+-------+---------+----------╯

Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 323.20ms (318.54ms CPU time)

Ran 2 test suites in 329.09ms (349.87ms CPU time): 23 tests passed, 0 failed, 0 skipped (23 total tests)
```

Invariants checked after every random call sequence:
1. `totalSupply() == address(weth).balance`
2. Sum of all actors' `balanceOf` == `address(weth).balance` (no WETH is created out of thin air)
3. `address(weth).balance == ghostDeposited - ghostWithdrawn` (handler's own bookkeeping)

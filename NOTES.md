# Notes 17: Wrapped Ether (WETH)

> Practical project: `17-wrapped-ether/src/WETH.sol`
> Tests: `forge test` (22 unit/fuzz tests + 3 invariants). Code walkthrough isi file ke aakhir mein hai.

**WETH (Wrapped Ether)** ek ERC-20 token hai jis ka har 1 token contract mein pare hue **1 ETH** ke barabar hai. ETH jama karo → WETH milta hai. WETH wapas karo → ETH milta hai.

---

## 1. ETH ERC-20 kyun nahi hai? ⭐⭐

| | **ETH** | **ERC-20 token** (jaise WETH, USDC) |
|---|---|---|
| Kya hai | Ethereum ki **apni (native)** currency | Ek **smart contract** jo hisaab rakhta hai |
| Balance kahan | Account ki state mein (`address.balance`) | Contract ki `mapping(address => uint256) balanceOf` mein |
| Bhejne ka tareeqa | `msg.value`, `call{value: x}("")` | `transfer()`, `approve()` + `transferFrom()` |
| `approve` / `allowance` | ❌ nahi hota | ✅ hota hai |
| Contract address | Koi nahi | Har token ka apna contract address |

ETH Ethereum ke standard ERC-20 se **pehle** bana tha. Woh protocol ka hissa hai, koi contract nahi. Is liye us mein `transfer`, `approve`, `transferFrom` jaise functions hain hi nahi.

**Masla:** DeFi protocols (Uniswap, Aave, Compound) ERC-20 interface ke liye likhe gaye hain. Agar har protocol ko ETH ke liye alag code likhna pare to code double, bugs zyada.

**Hal: WETH.** ETH ko ERC-20 ke "libaas" mein lapet do. Ab ETH bhi baaki tokens jaisa hai.

---

## 2. Misaal (analogy)

**Casino chips.** Casino mein naqd paisa (ETH) seedha table pe nahi chalta. Tum counter pe 1000 rupay do, 1000 ke **chips (WETH)** mil jaate hain. Har table (Uniswap, Aave) chips leta hai. Ghar jaate waqt chips counter pe wapas karo, poore 1000 rupay wapas.
- Counter (WETH contract) ke paas **hamesha utna hi naqd** hota hai jitne chips bahar hain. Yahi **1:1 backing** hai.
- Chips kisi ko de bhi sakte ho (`transfer`). Jis ke paas chips hain, woh counter se naqd le sakta hai.

---

## 3. Wrap aur Unwrap

| Kaam | Function | Kya hota hai | Events |
|---|---|---|---|
| **Wrap** | `deposit()` payable (ya seedha ETH bhejo → `receive()`) | `msg.value` jitne WETH **mint** | `Deposit`, `Transfer(0x0 → user)` |
| **Unwrap** | `withdraw(amount)` | `amount` WETH **burn**, utna ETH wapas | `Withdrawal`, `Transfer(user → 0x0)` |

- ⭐ **Mint** = naya token banana (supply barhti hai). **Burn** = token khatam karna (supply ghatti hai).
- ERC-20 ka riwaaj: mint ko `Transfer(address(0), to, amount)` aur burn ko `Transfer(from, address(0), amount)` event se dikhate hain, taake Etherscan jaise tools sahi balance dikhayein.

---

## 4. 1:1 backing aur totalSupply ⭐⭐

```solidity
function totalSupply() external view returns (uint256) {
    return address(this).balance;
}
```
- Hamare contract mein `totalSupply` ka **alag variable hi nahi**. Seedha contract ka ETH balance return hota hai. (Asal WETH9 bhi yehi karta hai.)
- Har deposit pe ETH aata hai aur utna WETH banta hai. Har withdraw pe WETH jalta hai aur utna ETH jata hai. Is liye **sab users ke WETH ka total = contract ka ETH**.
- Is ko **invariant** kehte hain: aisi baat jo **har haal mein, har transaction ke baad** sach rehni chahiye.

> ⚠️ Ek kona: koi `selfdestruct` (jo ab bhi bina `receive()` ke ETH zabardasti bhej sakta hai) ya block reward se ETH bhej de to contract ka balance barh jata hai magar kisi ka WETH nahi. Phir `totalSupply` sab balances ke total se zyada dikhega. Paisa kisi ka nahi doobta, bas "extra" ETH phansa rehta hai. Hamara invariant test isi liye **sum of balances == ETH** bhi check karta hai.

---

## 5. ERC-20 ke functions (yaad karne wali table)

| Function | Kaun call kare | Kaam |
|---|---|---|
| `name()` / `symbol()` / `decimals()` | koi bhi | "Wrapped Ether" / "WETH" / 18 |
| `totalSupply()` | koi bhi | Kul WETH |
| `balanceOf(a)` | koi bhi | `a` ke paas kitne WETH |
| `transfer(to, amt)` | malik | Apne WETH bhejo |
| `approve(spender, amt)` | malik | Spender ko itna kharch karne ki ijazat |
| `allowance(owner, spender)` | koi bhi | Abhi kitni ijazat baqi hai |
| `transferFrom(from, to, amt)` | spender | Ijazat se `from` ke WETH `to` ko bhejo |

### approve + transferFrom ka flow ⭐
Uniswap tumhare token tab tak nahi utha sakta jab tak tum ijazat na do:
1. Ali: `weth.approve(uniswapRouter, 5 WETH)` → ijazat di.
2. Ali: `router.swap(...)` → router andar se `weth.transferFrom(ali, pool, 5 WETH)` call karta hai.
3. Allowance 5 se 0 ho jaati hai.

**Do qadam kyun?** Contract ko pata nahi chalta ke koi token use bheja gaya (ERC-20 transfer pe koi callback nahi hota). Is liye user ijazat deta hai, aur contract khud token kheenchta hai aur saath hi apna kaam karta hai.

**Infinite approval:** `approve(spender, type(uint256).max)` → hamara contract is ko "unlimited" maanta hai aur kam nahi karta (gas bachti hai). ⚠️ Khatra: agar spender contract hack ho gaya to tumhara saara WETH le ja sakta hai.

---

## 6. DeFi composability ⭐

**Composability** = DeFi protocols **Lego blocks** ki tarah ek doosre se jur sakte hain, kyunke sab ek hi standard (ERC-20) bolte hain.
- **Uniswap V2/V3 ke pools** ETH ko seedha nahi rakhte; ETH/USDC pool asal mein **WETH/USDC** pool hai. Router tumhara ETH khud wrap kar deta hai.
- **Aave / Compound**: WETH ko collateral rakh sakte ho.
- **NFT marketplaces (OpenSea)**: offers/bids WETH mein hoti hain, kyunke `approve` ki wajah se marketplace baad mein tumhari ijazat se paisa utha sakta hai. Raw ETH ke saath yeh mumkin nahi.

---

## 7. Checks-Effects-Interactions (withdraw mein) ⭐

```solidity
uint256 bal = balanceOf[msg.sender];
if (bal < amount) revert InsufficientBalance(bal, amount);   // 1. CHECKS
balanceOf[msg.sender] = bal - amount;                        // 2. EFFECTS
(bool ok,) = payable(msg.sender).call{value: amount}("");    // 3. INTERACTIONS
if (!ok) revert EthTransferFailed();
```
Agar ETH **pehle** bhejte aur balance **baad** mein kam karte: hamla-awar ka contract `receive()` mein dobara `withdraw` call karta, balance abhi kam nahi hua hota, aur woh baar baar ETH nikal leta (**reentrancy**, 2016 ka DAO hack). CEI mein balance pehle hi kam ho chuka, dobara call pe check fail.

---

## 8. Invariant testing ⭐⭐

| Test ki qisam | Kya karta hai | Misaal |
|---|---|---|
| **Unit test** | Ek khaas scenario, khaas values | `test_Transfer` |
| **Fuzz test** | **Ek** function, **random inputs**, 256 dafa | `testFuzz_DepositThenWithdraw(uint96, uint96)` |
| **Invariant test** | **Bohat se functions**, random **order** mein, random inputs; har sequence ke baad ek sach check | `invariant_TotalSupplyEqualsEthBalance` |

### Handler kyun?
Agar Foundry seedha WETH ke functions random chalaye to zyada tar calls fail hongi (jaise 0 balance pe withdraw). **Handler** ek beech ka contract hai jo:
- random inputs ko **sahi range** mein laata hai (`bound(amount, 0, balanceOf(actor))`),
- users (actors) ko ETH deta hai (`vm.deal`),
- `vm.prank(actor)` se un ki taraf se call karta hai,
- **ghost variables** (`ghostDeposited`, `ghostWithdrawn`) mein apna hisaab rakhta hai.

`targetContract(address(handler))` → Foundry sirf handler ke `deposit`, `withdraw`, `transfer` random chalata hai.

### Hamare 3 invariants
1. `totalSupply() == address(weth).balance`
2. Sab actors ke `balanceOf` ka total == `address(weth).balance` (WETH hawa se nahi bana)
3. `address(weth).balance == ghostDeposited - ghostWithdrawn`

### Settings (`foundry.toml`)
```toml
[invariant]
runs = 64        # 64 alag random sequences
depth = 32       # har sequence mein 32 calls  → 64 × 32 = 2048 calls
fail_on_revert = false
```

---

## 9. Aam ghaltiyan ⚠️

1. ⚠️ **Withdraw mein pehle ETH bhejna, phir balance kam karna.** Reentrancy.
2. ⚠️ **`transfer()` / `send()` se ETH bhejna.** Sirf 2300 gas dete hain; smart-wallet receivers fail ho sakte hain. `call{value: ...}("")` + success check use karo.
3. ⚠️ **`call` ka return value check na karna.** ETH nahi gaya magar balance kat gaya → user ka paisa gum.
4. ⚠️ **`receive()` na likhna.** Seedha ETH bhejne pe revert ho jata, users ko hamesha `deposit()` call karna parta.
5. ⚠️ **`deposit` ko `payable` na banana.** ETH ke saath call revert.
6. ⚠️ **`transferFrom` mein allowance kam na karna.** Spender ek ijazat se baar baar token utha leta.
7. ⚠️ **Yeh samajhna ke WETH ki qeemat ETH se alag hai.** Nahi, 1 WETH = hamesha 1 ETH, kyunke kabhi bhi 1:1 unwrap ho sakta hai.
8. ⚠️ **`decimals` ko asal decimal samajhna.** Solidity mein decimal nahi; `decimals = 18` sirf display ke liye hai (1 WETH = 10¹⁸ smallest units, bilkul wei ki tarah).

---

## 10. Code walkthrough: WETH.sol

### Part 1: Metadata
```solidity
string public constant name = "Wrapped Ether";
string public constant symbol = "WETH";
uint8 public constant decimals = 18;
```
- `public constant` → getter function khud ban jata hai (`weth.name()`), aur storage use nahi hoti (sasta).
- `decimals = 18` taake WETH ki units bilkul wei jaisi hon: 1 ETH = 10¹⁸ wei → 10¹⁸ WETH units.

### Part 2: Storage
```solidity
mapping(address => uint256) public balanceOf;
mapping(address => mapping(address => uint256)) public allowance;
```
- `balanceOf[ali]` = Ali ke WETH.
- `allowance[ali][uniswap]` = Uniswap Ali ke kitne WETH kharch kar sakta hai. **Nested mapping.**
- `totalSupply` ka variable nahi, kyunke woh ETH balance se nikalta hai.

### Part 3: Events aur Errors
```solidity
event Deposit(address indexed account, uint256 amount);
event Withdrawal(address indexed account, uint256 amount);
event Transfer(address indexed from, address indexed to, uint256 amount);
event Approval(address indexed owner, address indexed spender, uint256 amount);

error InsufficientBalance(uint256 available, uint256 required);
error InsufficientAllowance(uint256 available, uint256 required);
error ZeroAddress();
error EthTransferFailed();
```
- `Transfer` aur `Approval` **ERC-20 standard** ke events hain (naam aur parameters bilkul yehi hone chahiye taake wallets samjhein).
- `Deposit` / `Withdrawal` WETH ke apne events hain.
- Custom errors mein data: `InsufficientBalance(1 ether, 2 ether)` se foran pata chalta hai kitna tha aur kitna manga.

### Part 4: deposit() aur receive() ⭐
```solidity
function deposit() public payable {
    balanceOf[msg.sender] += msg.value;
    emit Deposit(msg.sender, msg.value);
    emit Transfer(address(0), msg.sender, msg.value);
}

receive() external payable {
    deposit();
}
```
- `payable` → ETH saath aata hai, aur contract ke balance mein **khud** jud jata hai (hamein kuch likhna nahi parta).
- `msg.value` jitna WETH mint → 1:1.
- `deposit` **public** hai (external nahi), kyunke `receive()` isay **andar se** call karta hai.
- Yahan koi interaction (bahar call) nahi, is liye reentrancy ka khatra nahi.
- 0 ETH ka deposit bhi chalta hai (koi nuqsan nahi, bas 0 mint). Asal WETH9 bhi yehi karta hai.

### Part 5: withdraw() ⭐⭐
```solidity
function withdraw(uint256 amount) external {
    uint256 bal = balanceOf[msg.sender];
    if (bal < amount) revert InsufficientBalance(bal, amount);

    balanceOf[msg.sender] = bal - amount;
    emit Withdrawal(msg.sender, amount);
    emit Transfer(msg.sender, address(0), amount);

    (bool ok,) = payable(msg.sender).call{value: amount}("");
    if (!ok) revert EthTransferFailed();
}
```
- `bal` local variable mein rakha → storage se ek hi dafa parha (gas bachat).
- Check, phir burn, phir events, **aakhir mein** ETH → CEI.
- `bal - amount` underflow nahi hoga kyunke upar check ho chuka (aur 0.8+ waise bhi revert karta).
- Agar receiver ETH na le (`NoReceive` contract test mein), to `EthTransferFailed` → poori transaction revert → burn bhi undo, WETH wapas.

### Part 6: totalSupply()
```solidity
function totalSupply() external view returns (uint256) {
    return address(this).balance;
}
```
- `view` → sirf parhta hai. Har WETH ke peeche ETH hai, is liye supply = ETH balance.

### Part 7: transfer() aur approve()
```solidity
function transfer(address to, uint256 amount) external returns (bool) {
    _transfer(msg.sender, to, amount);
    return true;
}

function approve(address spender, uint256 amount) external returns (bool) {
    if (spender == address(0)) revert ZeroAddress();
    allowance[msg.sender][spender] = amount;
    emit Approval(msg.sender, spender, amount);
    return true;
}
```
- ERC-20 standard kehta hai ke yeh `bool` return karein. Hum ghalti pe revert karte hain, aur kamyabi pe `true`.
- `approve` purani value ko **overwrite** karta hai (jama nahi karta). 5 di thi, phir 3 di → ab 3.

### Part 8: transferFrom() ⭐
```solidity
function transferFrom(address from, address to, uint256 amount) external returns (bool) {
    uint256 allowed = allowance[from][msg.sender];
    if (allowed != type(uint256).max) {
        if (allowed < amount) revert InsufficientAllowance(allowed, amount);
        allowance[from][msg.sender] = allowed - amount;
    }
    _transfer(from, to, amount);
    return true;
}
```
- `msg.sender` = **spender** (jaise Uniswap), `from` = asal malik.
- Pehle ijazat check aur kam, phir asal transfer.
- `type(uint256).max` = unlimited approval → kam nahi karte (WETH9 bhi yehi karta hai).

### Part 9: _transfer() (internal)
```solidity
function _transfer(address from, address to, uint256 amount) internal {
    if (to == address(0)) revert ZeroAddress();
    uint256 bal = balanceOf[from];
    if (bal < amount) revert InsufficientBalance(bal, amount);

    balanceOf[from] = bal - amount;
    balanceOf[to] += amount;
    emit Transfer(from, to, amount);
}
```
- `transfer` aur `transferFrom` dono isay use karte hain → code dobara nahi likhna para.
- Zero address ko bhejna mana, kyunke woh token **hamesha ke liye gum** ho jata (aur us ke peeche ka ETH phans jata). WETH khatam karna ho to `withdraw` karo.
- `internal` → bahar se call nahi ho sakta.

---

## 11. Tests (22 + 3 invariants)

| Group | Tests |
|---|---|
| Metadata | `test_Metadata` |
| Deposit / receive | `test_DepositMintsOneToOne`, `test_DepositEmitsEvents`, `test_ReceiveCallsDeposit`, `test_DepositZeroIsHarmless` |
| Withdraw | `test_WithdrawBurnsAndSendsEth`, `test_WithdrawEmitsEvents`, `test_RevertWhen_WithdrawMoreThanBalance`, `test_RevertWhen_ReceiverRejectsEth` |
| Transfer | `test_Transfer`, `test_SaraCanUnwrapReceivedWeth`, `test_RevertWhen_TransferMoreThanBalance`, `test_RevertWhen_TransferToZeroAddress` |
| Approve / transferFrom | `test_Approve`, `test_RevertWhen_ApproveZeroAddress`, `test_TransferFromUsesAllowance`, `test_InfiniteApprovalIsNotReduced`, `test_RevertWhen_TransferFromWithoutAllowance`, `test_RevertWhen_TransferFromMoreThanBalance` |
| Fuzz | `testFuzz_DepositThenWithdraw`, `testFuzz_WithdrawMoreAlwaysReverts` |
| Script | `test_DeployScript` |
| Invariants | `invariant_TotalSupplyEqualsEthBalance`, `invariant_SumOfBalancesEqualsEthBalance`, `invariant_GhostAccounting` |

- `test_SaraCanUnwrapReceivedWeth`: Ali ne wrap kiya, Sara ko WETH bheja, Sara ne unwrap kar ke ETH le liya. Yeh dikhata hai ke **WETH ka malik hi ETH ka malik hai**.
- `uint96` fuzz inputs isliye ke values itni bari na hon ke `vm.deal` ya hisaab mein masla aaye (2⁹⁶ wei bhi duniya ke kul ETH se zyada hai).

---

## 12. Ek line mein yaad karo
- **ETH native hai, ERC-20 nahi** → `transfer/approve/transferFrom` nahi hote
- **WETH** = ETH ka ERC-20 libaas; **deposit** = wrap (mint), **withdraw** = unwrap (burn)
- **1:1 backing**: har WETH ke peeche 1 ETH → `totalSupply == address(this).balance`
- **receive()** → seedha ETH bhejo to bhi deposit
- **Mint** = `Transfer(0x0 → user)`, **Burn** = `Transfer(user → 0x0)`
- **approve + transferFrom** = ijazat do, phir contract khud token kheenche (Uniswap, OpenSea)
- **Composability** = sab ERC-20 bolte hain → Lego ki tarah jurte hain; Uniswap pools WETH use karte hain
- **CEI in withdraw** = pehle balance kam, phir ETH bhejo → reentrancy se bachao
- **Invariant test** = random functions random order mein, har dafa ek sach check; **handler** inputs sahi range mein laata hai
- **Casino chips**: naqd do, chips lo; chips wapas, naqd wapas

# MIPS-7X-Extended-Single-Cycle-Processor-with-Custom-Instruction-Set

This project extends the standard single-cycle MIPS processor architecture to support 7 custom instructions: lwseq, bnem, swand, swinc, swn, bclean, and balnpos. The core architecture has been upgraded by implementing a third register read port , a dedicated hardware comparator , and an independent Status Register to handle complex three-register operations and conditional branching without breaking the standard single-cycle design constraints.

---

## 🛠️ Architectural Modifications
To overcome the physical bottlenecks of the standard MIPS datapath, the following hardware upgrades were implemented:

1. **Third Read Port (`readdata3`):** Expanded the Register File to support simultaneous reading of a third register, directly indexed by the `rd` field (`instruction[15:11]`).
2. **Hardware Comparator:** A dedicated 32-bit external hardware comparator built outside the ALU to instantly match the memory read data bus against the `rt` register value.
3. **Store-Data Multiplexer (MUX):** Controlled by a new `storesrc` signal to dynamically choose between `$rt`, `$rt + 1` (for `swinc`), or `$rd` (for `swand`) to be written into Data Memory.
4. **Status Register:** A sequential register that latches the Zero (Z), Negative (N), and Overflow (V) flags from the ALU on every positive clock edge.

---

## 📑 Custom Instructions Detail

### 1. Arithmetic & Memory Operations
* **`swinc $rs, $rt, imm` (I-Type, Opcode: 44):** Calculates the target address via ALU (`$rs + imm`) while a dedicated internal wire increments `$rt` by 1 (`$rt + 1`). The incremented value is dynamically stored in the memory.
* **`swand $rd, $rs, $rt` (R-Type, Funct: 45):** Computes the target address by executing a bitwise **AND** operation between `$rs` and `$rt` inside the ALU. The store data is fetched via the 3rd read port (`$rd`).
* **`lwseq $rd, $rs, $rt, shamt` (R-Type, Funct: 22):** Calculates memory address (`$rs + shamt`). If the fetched memory data matches `$rt`, the external hardware comparator outputs `1`, writing it to the destination register `$rd`.
* **`swn $rs, $rt` (I-Type, Opcode: 38):** Conditional store based on the Status Register. The write enable signal is gated: `memwrite_final = memwrite_control && ((!is_swn) || status_n)`. If the Negative (N) flag is 0, it acts as a `NOP`.

### 2. Conditional Branching & Jumps
* **`bnem $rd, $rs, $rt, shamt` (R-Type, Funct: 25):** Calculates target memory address (`$rs + shamt`) and compares it with `$rt`. If they are unequal, the `bnem_taken` signal triggers the highest priority in the PC update MUX, instantly forcing the PC to load the branch target from the 3rd read port (`$rd`).
* **`bclean target` (J-Type, Opcode: 25):** Evaluates whether the previous arithmetic state is clean using the logic: `(~status_z) && (~status_n) && (~status_v)`. If true, performs a pseudo-direct jump.
* **`balnpos target` (J-Type, Opcode: 29):** Acts as a conditional `jal`. If `status_z || status_n` evaluates to true, the return address (`PC + 4`) is automatically backed up to Register 31 (`$ra`) before executing the jump.

---

## 💻 Simulation & Testing
The design was verified using custom testbenches containing tailored initialization files (`initIM.dat`, `initReg.dat`, and `initDM.dat`). 

### Key Verification Milestones:
* **`swinc` at PC=0:** Correctly stored the incremented word (`65`) into the byte-addressable Big-Endian memory structure.
* **`swand` at PC=4:** Successfully verified bitwise addressing and 3rd-port read routing.
* **`lwseq` at PC=8:** External comparator caught the trap value, yielding a true high flag output.
* **Branch Priority Validation:** The simulator accurately processed non-branching conditions (`balnpos` failure at PC=12), targeted register jumping (`bnem` at PC=16), and structural skipping (`bclean` at PC=20).

---

## 📜 Conclusion
The successful implementation and simulation of these seven custom instructions demonstrate that the MIPS single-cycle datapath can be significantly extended without disrupting its core functionality. By introducing a third read port, an independent hardware comparator, and status-driven gating logic, we successfully accommodated complex three-register operations and conditional branching under strict simulation constraints.

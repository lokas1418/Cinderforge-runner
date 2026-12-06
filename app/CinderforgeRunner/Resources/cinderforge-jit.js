// Cinderforge Runner — StikDebug JIT script (original).
// Implements the documented iOS 26/27 universal protocol:
//   brk #0xf00d, x16 = 0  → detach
//   brk #0xf00d, x16 = 1  → prepare RX region (allocate if x0 == 0)
//
// This is a PoC script. It does not service Wine faults. Do not call brk
// until CS_DEBUGGED is set; an unanswered brk crashes the process.
//
// Protocol reference: StikJIT INTEGRATION.md (StikDebug/StikJIT).

function leHexToBigInt(hexStr) {
    const bytes = [];
    for (let i = 0; i < hexStr.length; i += 2) {
        bytes.push(parseInt(hexStr.substr(i, 2), 16));
    }
    let num = 0n;
    for (let i = 7; i >= 0; i--) {
        num = (num << 8n) | BigInt(bytes[i] || 0);
    }
    return num;
}

function bigIntToLeHex(num) {
    const bytes = [];
    for (let i = 0; i < 8; i++) {
        bytes.push(Number(num & 0xFFn));
        num >>= 8n;
    }
    return bytes.map(function (b) { return b.toString(16).padStart(2, "0"); }).join("");
}

function leHexToU32(hexStr) {
    return parseInt(hexStr.match(/../g).reverse().join(""), 16);
}

function brkImmediate(u32) {
    return (u32 >> 5) & 0xFFFF;
}

const pid = get_pid();
log("Cinderforge JIT: pid=" + pid);
log("Cinderforge JIT: attach=" + send_command("vAttach;" + pid.toString(16)));

// Best-effort: let the app handle its own faults. SIGTRAP (5) stays ours.
send_command("QSetIgnoredExceptions:EXC_BAD_ACCESS;EXC_BAD_INSTRUCTION");
const pass = [];
for (let s = 1; s <= 31; s++) {
    if (s !== 5) {
        pass.push(s.toString(16));
    }
}
send_command("QPassSignals:" + pass.join(";"));

let detached = false;
while (!detached) {
    const stop = send_command("c");
    if (typeof stop === "string" && /^[WX]/.test(stop)) {
        log("Cinderforge JIT: inferior exited " + stop);
        break;
    }

    const tidMatch = /T[0-9a-f]+thread:(?<tid>[0-9a-f]+);/.exec(stop);
    const pcMatch = /20:(?<reg>[0-9a-f]{16});/.exec(stop);
    if (!tidMatch || !pcMatch) {
        continue;
    }
    const tid = tidMatch.groups.tid;
    const pc = leHexToBigInt(pcMatch.groups.reg);

    const instrHex = send_command("m" + pc.toString(16) + ",4");
    const instrOk = typeof instrHex === "string" && /^[0-9a-fA-F]{8}$/.test(instrHex);
    const instrU32 = instrOk ? leHexToU32(instrHex) : 0;
    const isBrk = instrOk && ((instrU32 & 0xFFE0001F) >>> 0) === 0xD4200000;
    if (!isBrk) {
        continue;
    }

    send_command("P20=" + bigIntToLeHex(pc + 4n) + ";thread:" + tid + ";");

    const imm = brkImmediate(instrU32);
    const x16Match = /10:(?<reg>[0-9a-f]{16});/.exec(stop);
    if (imm !== 0xf00d || !x16Match) {
        send_command("P0=" + bigIntToLeHex(0n) + ";thread:" + tid + ";");
        continue;
    }

    const x0Match = /00:(?<reg>[0-9a-f]{16});/.exec(stop);
    const x1Match = /01:(?<reg>[0-9a-f]{16});/.exec(stop);
    const x0 = x0Match ? leHexToBigInt(x0Match.groups.reg) : 0n;
    const x1 = x1Match ? leHexToBigInt(x1Match.groups.reg) : 0n;
    const x16 = leHexToBigInt(x16Match.groups.reg);

    if (x16 === 0n) {
        log("Cinderforge JIT: detach");
        send_command("D");
        detached = true;
    } else if (x16 === 1n) {
        let addr = x0;
        if (x0 === 0n && x1 !== 0n) {
            const alloc = send_command("_M" + x1.toString(16) + ",rx");
            if (alloc && alloc.length > 0) {
                addr = BigInt("0x" + alloc);
                log("Cinderforge JIT: allocated 0x" + addr.toString(16));
            }
        }
        if (addr !== 0n && x1 !== 0n) {
            const prepared = prepare_memory_region(addr, x1);
            log("Cinderforge JIT: prepare=" + prepared);
        }
        send_command("P0=" + bigIntToLeHex(addr) + ";thread:" + tid + ";");
    } else {
        send_command("P0=" + bigIntToLeHex(0n) + ";thread:" + tid + ";");
    }
}

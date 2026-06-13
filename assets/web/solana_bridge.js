// Duelverse <-> Solana glue, evaluated by Godot's JavaScriptBridge at startup.
// All calls are async; results land in window.duelverse.results[id] as
// {done:true, ok:bool, value|error} so GDScript can poll them.
(function () {
  if (window.duelverse) return;

  const PROGRAM_ID = "2A2Mkv1NnfMX2KzEUzHVyx1MH1MRWSyxTrFKJr6ipBY4";
  const DEFAULT_AUTHORITY = "ExzZiDpjjrKZBZcKyfCzFyVZzFdP23bPaGrQLv99ky2c";
  const WEB3_CDN = "https://unpkg.com/@solana/web3.js@1/lib/index.iife.min.js";
  const VAULT_SPACE = 8 + 32 + 16 + 4 + 4 + 1;

  const dv = {
    results: {},
    pubkey: null,
    _web3: null,
    _conn: null,
  };
  window.duelverse = dv;

  function rpcUrl() {
    const p = new URLSearchParams(window.location.search).get("rpc");
    return p || "https://api.devnet.solana.com";
  }

  function authorityPubkey() {
    return new URLSearchParams(window.location.search).get("authority") || DEFAULT_AUTHORITY;
  }

  async function web3() {
    if (dv._web3) return dv._web3;
    if (!window.solanaWeb3) {
      await new Promise((resolve, reject) => {
        const s = document.createElement("script");
        s.src = WEB3_CDN;
        s.onload = resolve;
        s.onerror = () => reject(new Error("failed to load web3.js"));
        document.head.appendChild(s);
      });
    }
    dv._web3 = window.solanaWeb3;
    dv._conn = new dv._web3.Connection(rpcUrl(), "confirmed");
    return dv._web3;
  }

  function run(id, fn) {
    dv.results[id] = { done: false };
    fn()
      .then((value) => (dv.results[id] = { done: true, ok: true, value }))
      .catch((e) => (dv.results[id] = { done: true, ok: false, error: String(e && e.message ? e.message : e) }));
  }

  async function discriminator(name) {
    const data = new TextEncoder().encode("global:" + name);
    const hash = await crypto.subtle.digest("SHA-256", data);
    return new Uint8Array(hash).slice(0, 8);
  }

  function u64le(n) {
    const b = new Uint8Array(8);
    let v = BigInt(Math.round(n));
    for (let i = 0; i < 8; i++) {
      b[i] = Number(v & 0xffn);
      v >>= 8n;
    }
    return b;
  }

  function u64Number(n) {
    if (typeof n === "bigint") return n;
    if (typeof n === "number") return BigInt(Math.round(n));
    return BigInt(String(n));
  }

  function concat(...arrs) {
    const total = arrs.reduce((s, a) => s + a.length, 0);
    const out = new Uint8Array(total);
    let off = 0;
    for (const a of arrs) {
      out.set(a, off);
      off += a.length;
    }
    return out;
  }

  async function vaultPda(w3, owner) {
    const [pda] = await w3.PublicKey.findProgramAddress(
      [new TextEncoder().encode("vault"), owner.toBuffer()],
      new w3.PublicKey(PROGRAM_ID)
    );
    return pda;
  }

  async function matchPda(w3, host, seed) {
    const [pda] = await w3.PublicKey.findProgramAddress(
      [new TextEncoder().encode("match"), host.toBuffer(), u64le(seed)],
      new w3.PublicKey(PROGRAM_ID)
    );
    return pda;
  }

  async function provider() {
    const p = window.phantom?.solana || window.solana;
    if (!p || !p.isPhantom) throw new Error("PHANTOM_NOT_FOUND");
    return p;
  }

  async function sendIx(keys, data) {
    const w3 = await web3();
    const ph = await provider();
    const owner = new w3.PublicKey(dv.pubkey);
    const ix = new w3.TransactionInstruction({
      programId: new w3.PublicKey(PROGRAM_ID),
      keys,
      data: w3.Buffer ? w3.Buffer.from(data) : data,
    });
    const tx = new w3.Transaction().add(ix);
    tx.feePayer = owner;
    tx.recentBlockhash = (await dv._conn.getLatestBlockhash()).blockhash;
    const { signature } = await ph.signAndSendTransaction(tx);
    await dv._conn.confirmTransaction(signature, "confirmed");
    return signature;
  }

  dv.connect = (id) =>
    run(id, async () => {
      await web3();
      const ph = await provider();
      const res = await ph.connect();
      dv.pubkey = res.publicKey.toString();
      return dv.pubkey;
    });

  dv.getVault = (id) =>
    run(id, async () => {
      const w3 = await web3();
      const owner = new w3.PublicKey(dv.pubkey);
      const pda = await vaultPda(w3, owner);
      const info = await dv._conn.getAccountInfo(pda);
      if (!info) return { exists: false };
      const d = info.data;
      const rent = await dv._conn.getMinimumBalanceForRentExemption(VAULT_SPACE);
      let username = "";
      for (let i = 40; i < 56 && d[i] !== 0; i++) username += String.fromCharCode(d[i]);
      const dvw = new DataView(d.buffer, d.byteOffset);
      return {
        exists: true,
        lamports: info.lamports,
        spendable: Math.max(0, info.lamports - rent),
        username,
        wins: dvw.getUint32(56, true),
        losses: dvw.getUint32(60, true),
      };
    });

  dv.createVault = (id, lamports) =>
    run(id, async () => {
      const w3 = await web3();
      const owner = new w3.PublicKey(dv.pubkey);
      const pda = await vaultPda(w3, owner);
      const data = concat(await discriminator("create_vault"), u64le(lamports));
      return sendIx(
        [
          { pubkey: owner, isSigner: true, isWritable: true },
          { pubkey: pda, isSigner: false, isWritable: true },
          { pubkey: w3.SystemProgram.programId, isSigner: false, isWritable: false },
        ],
        data
      );
    });

  dv.deposit = (id, lamports) =>
    run(id, async () => {
      const w3 = await web3();
      const owner = new w3.PublicKey(dv.pubkey);
      const pda = await vaultPda(w3, owner);
      const data = concat(await discriminator("deposit"), u64le(lamports));
      return sendIx(
        [
          { pubkey: owner, isSigner: true, isWritable: true },
          { pubkey: pda, isSigner: false, isWritable: true },
          { pubkey: w3.SystemProgram.programId, isSigner: false, isWritable: false },
        ],
        data
      );
    });

  dv.withdraw = (id, lamports) =>
    run(id, async () => {
      const w3 = await web3();
      const owner = new w3.PublicKey(dv.pubkey);
      const pda = await vaultPda(w3, owner);
      const data = concat(await discriminator("withdraw"), u64le(lamports));
      return sendIx(
        [
          { pubkey: owner, isSigner: true, isWritable: true },
          { pubkey: pda, isSigner: false, isWritable: true },
        ],
        data
      );
    });

  dv.setUsername = (id, name) =>
    run(id, async () => {
      const w3 = await web3();
      const owner = new w3.PublicKey(dv.pubkey);
      const pda = await vaultPda(w3, owner);
      const nameBytes = new TextEncoder().encode(name);
      const len = new Uint8Array(4);
      new DataView(len.buffer).setUint32(0, nameBytes.length, true);
      const data = concat(await discriminator("set_username"), len, nameBytes);
      return sendIx(
        [
          { pubkey: owner, isSigner: true, isWritable: false },
          { pubkey: pda, isSigner: false, isWritable: true },
        ],
        data
      );
    });

  dv.createMatchFromVault = (id, lamports) =>
    run(id, async () => {
      const w3 = await web3();
      const owner = new w3.PublicKey(dv.pubkey);
      const vault = await vaultPda(w3, owner);
      const seed = u64Number(Date.now());
      const matchAccount = await matchPda(w3, owner, seed);
      const authority = new w3.PublicKey(authorityPubkey());
      const data = concat(
        await discriminator("create_match_from_vault"),
        u64le(seed),
        u64le(lamports)
      );
      const signature = await sendIx(
        [
          { pubkey: owner, isSigner: true, isWritable: true },
          { pubkey: vault, isSigner: false, isWritable: true },
          { pubkey: authority, isSigner: false, isWritable: false },
          { pubkey: matchAccount, isSigner: false, isWritable: true },
          { pubkey: w3.SystemProgram.programId, isSigner: false, isWritable: false },
        ],
        data
      );
      return {
        signature,
        host: owner.toString(),
        authority: authority.toString(),
        seed: seed.toString(),
        stakeLamports: String(Math.round(lamports)),
        matchAccount: matchAccount.toString(),
      };
    });

  dv.joinMatchFromVault = (id, hostBase58, seed) =>
    run(id, async () => {
      const w3 = await web3();
      const challenger = new w3.PublicKey(dv.pubkey);
      const vault = await vaultPda(w3, challenger);
      const host = new w3.PublicKey(hostBase58);
      const matchAccount = await matchPda(w3, host, u64Number(seed));
      const data = await discriminator("join_match_from_vault");
      const signature = await sendIx(
        [
          { pubkey: challenger, isSigner: true, isWritable: true },
          { pubkey: vault, isSigner: false, isWritable: true },
          { pubkey: matchAccount, isSigner: false, isWritable: true },
        ],
        data
      );
      return {
        signature,
        host: host.toString(),
        challenger: challenger.toString(),
        seed: String(seed),
        matchAccount: matchAccount.toString(),
      };
    });

  dv.cancelVaultMatch = (id, hostBase58, seed) =>
    run(id, async () => {
      const w3 = await web3();
      const owner = new w3.PublicKey(dv.pubkey);
      const host = new w3.PublicKey(hostBase58);
      if (!owner.equals(host)) throw new Error("ONLY_HOST_CAN_CANCEL");
      const vault = await vaultPda(w3, owner);
      const matchAccount = await matchPda(w3, host, u64Number(seed));
      const data = await discriminator("cancel_vault");
      return sendIx(
        [
          { pubkey: owner, isSigner: true, isWritable: true },
          { pubkey: vault, isSigner: false, isWritable: true },
          { pubkey: matchAccount, isSigner: false, isWritable: true },
        ],
        data
      );
    });

  // Battle royale: pay the entry fee into a server-opened pool. The PDA comes
  // from the server (match setup); enter_royale reads the fee from the account
  // and transfers it from the player's wallet — one Phantom signature.
  dv.enterRoyale = (id, royaleBase58) =>
    run(id, async () => {
      const w3 = await web3();
      const player = new w3.PublicKey(dv.pubkey);
      const royale = new w3.PublicKey(royaleBase58);
      const data = await discriminator("enter_royale");
      const signature = await sendIx(
        [
          { pubkey: player, isSigner: true, isWritable: true },
          { pubkey: royale, isSigner: false, isWritable: true },
          { pubkey: w3.SystemProgram.programId, isSigner: false, isWritable: false },
        ],
        data
      );
      return { signature, royale: royale.toString(), player: player.toString() };
    });
})();

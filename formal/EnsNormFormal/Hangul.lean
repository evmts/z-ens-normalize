namespace EnsNormFormal

-- Hangul syllable constants (Unicode Standard §3.12 / src/nf/nf.zig)
def S0 : Nat := 0xAC00
def L0 : Nat := 0x1100
def V0 : Nat := 0x1161
def T0 : Nat := 0x11A7
def L_COUNT : Nat := 19
def V_COUNT : Nat := 21
def T_COUNT : Nat := 28
def N_COUNT : Nat := V_COUNT * T_COUNT -- 588
def S_COUNT : Nat := L_COUNT * N_COUNT -- 11172
def S1 : Nat := S0 + S_COUNT
def L1 : Nat := L0 + L_COUNT
def V1 : Nat := V0 + V_COUNT
def T1 : Nat := T0 + T_COUNT

-- ============================================================
-- 5. Unicode Hangul Algorithmic Roundtrip (mirrors src/nf/nf.zig)
-- ============================================================

def isHangul (cp : Nat) : Bool :=
  S0 ≤ cp && cp < S1

/-- Algorithmic Hangul decomposition (NFD), matching `NF.decomposed` in `src/nf/nf.zig`. -/
def hangulDecompose (cp : Nat) : List Nat :=
  if S0 ≤ cp ∧ cp < S1 then
    let sIndex := cp - S0
    let lIndex := sIndex / N_COUNT
    let vIndex := (sIndex % N_COUNT) / T_COUNT
    let tIndex := sIndex % T_COUNT
    if tIndex > 0 then [L0 + lIndex, V0 + vIndex, T0 + tIndex]
    else [L0 + lIndex, V0 + vIndex]
  else
    [cp]

/-- Algorithmic Hangul pairwise composition (NFC), matching `NF.composePair` in `src/nf/nf.zig`. -/
def hangulComposePair (a b : Nat) : Option Nat :=
  if L0 ≤ a ∧ a < L1 ∧ V0 ≤ b ∧ b < V1 then
    some (S0 + (a - L0) * N_COUNT + (b - V0) * T_COUNT)
  else if S0 ≤ a ∧ a < S1 ∧ T0 < b ∧ b < T1 ∧ (a - S0) % T_COUNT = 0 then
    some (a + (b - T0))
  else
    none

/-- Sequential composition of a Hangul jamo sequence `[L, V]` or `[L, V, T]`. -/
def hangulCompose : List Nat → Option Nat
  | [l, v] => hangulComposePair l v
  | [l, v, t] =>
    match hangulComposePair l v with
    | some lv => hangulComposePair lv t
    | none => none
  | _ => none

set_option maxRecDepth 8192 in
/-- Exact roundtrip theorem for ALL 11,172 Unicode Hangul syllables:
    `NFC(NFD(cp)) = cp`. -/
theorem hangul_decompose_compose_roundtrip (cp : Nat) (hlo : S0 ≤ cp) (hhi : cp < S1) :
    hangulCompose (hangulDecompose cp) = some cp := by
  have hS0 : S0 = 44032 := rfl
  have hS1 : S1 = 55204 := rfl
  have hL0 : L0 = 4352 := rfl
  have hL1 : L1 = 4371 := rfl
  have hV0 : V0 = 4449 := rfl
  have hV1 : V1 = 4470 := rfl
  have hT0 : T0 = 4519 := rfl
  have hT1 : T1 = 4547 := rfl
  have hN : N_COUNT = 588 := rfl
  have hT : T_COUNT = 28 := rfl
  unfold hangulDecompose
  dsimp only
  rw [ite_eq_left ⟨hlo, hhi⟩]
  rw [hS0] at hlo
  rw [hS1] at hhi
  rw [hS0, hL0, hV0, hT0, hN, hT]
  have hlv_pair :
      hangulComposePair (4352 + (cp - 44032) / 588) (4449 + (cp - 44032) % 588 / 28) =
        some (cp - (cp - 44032) % 28) := by
    unfold hangulComposePair
    rw [hS0, hL0, hL1, hV0, hV1, hN, hT]
    have hlv_cond :
        4352 ≤ 4352 + (cp - 44032) / 588 ∧ 4352 + (cp - 44032) / 588 < 4371 ∧
        4449 ≤ 4449 + (cp - 44032) % 588 / 28 ∧ 4449 + (cp - 44032) % 588 / 28 < 4470 := by
      omega
    rw [ite_eq_left hlv_cond]
    apply congrArg some
    omega
  by_cases ht : (cp - 44032) % 28 > 0
  · rw [ite_eq_left ht]
    dsimp only [hangulCompose]
    rw [hlv_pair]
    dsimp only
    unfold hangulComposePair
    rw [hS0, hS1, hL0, hL1, hV0, hV1, hT0, hT1, hT]
    have hnot_lv : ¬(4352 ≤ cp - (cp - 44032) % 28 ∧ cp - (cp - 44032) % 28 < 4371 ∧
        4449 ≤ 4519 + (cp - 44032) % 28 ∧ 4519 + (cp - 44032) % 28 < 4470) := by
      omega
    have hlvt_cond :
        44032 ≤ cp - (cp - 44032) % 28 ∧ cp - (cp - 44032) % 28 < 55204 ∧
        4519 < 4519 + (cp - 44032) % 28 ∧ 4519 + (cp - 44032) % 28 < 4547 ∧
        (cp - (cp - 44032) % 28 - 44032) % 28 = 0 := by
      omega
    rw [ite_eq_right hnot_lv, ite_eq_left hlvt_cond]
    apply congrArg some
    omega
  · rw [ite_eq_right ht]
    dsimp only [hangulCompose]
    rw [hlv_pair]
    apply congrArg some
    omega

/-- Both branches of NFD emit exactly the Jamo components consumed by NFC. -/
theorem hangul_decompose_length (cp : Nat) (lo : S0 ≤ cp) (hi : cp < S1) :
    (hangulDecompose cp).length = if (cp - S0) % T_COUNT > 0 then 3 else 2 := by
  by_cases h : (cp - S0) % T_COUNT > 0 <;> simp [hangulDecompose, lo, hi, h]

/-- Each emitted Jamo belongs to a modern composition range. The sentinel
    T0 denotes an absent final consonant and must never be emitted. -/
theorem hangul_decompose_jamo_ranges (cp j : Nat) (lo : S0 ≤ cp) (hi : cp < S1)
    (member : j ∈ hangulDecompose cp) :
    (L0 ≤ j ∧ j < L1) ∨ (V0 ≤ j ∧ j < V1) ∨ (T0 < j ∧ j < T1) := by
  by_cases trailing : (cp - S0) % T_COUNT > 0 <;>
    simp [hangulDecompose, lo, hi, trailing] at member <;>
    simp only [S1, S_COUNT, N_COUNT, L1, V1, T1, S0, L0, V0, T0,
      L_COUNT, V_COUNT, T_COUNT] at lo hi member trailing ⊢ <;>
    omega

end EnsNormFormal

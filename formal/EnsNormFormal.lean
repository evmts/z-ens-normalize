import EnsNormFormal.Hangul

/-
  EnsNormFormal.lean

  Formal verification of core ENSIP-15 and Unicode NF invariants mirrored by
  evmts/z-ens-normalize (`src/ensip15/ensip15.zig`, `src/ensip15/utils.zig`,
  and `src/nf/nf.zig`):

  1. Dot-boundary label splitting and joining (`utils.split`, `utils.join`):
     exact roundtrip bijection, dot-freedom of extracted labels, and label-count
     preservation.
  2. ASCII case folding and separator preservation (`asciiLower`).
  3. ENSIP-15 label validators:
     - Leading-underscore automaton (`Ensip15.checkLeadingUnderscore`)
     - Label-extension `--` rule at indices 2..3 (`Ensip15.checkLabelExtension`)
     - Fenced-character placement automaton (`Ensip15.checkFenced`)
  4. Compositional pipeline idempotence (`normalizeName_idempotent`) and
     concrete ASCII ENSIP-15 instantiation (`normalizeAsciiName_idempotent`).
  5. Unicode Hangul algorithmic decomposition/composition roundtrip for all
     11,172 syllables (`src/nf/nf.zig`).
  6. Script-group selection and validation (`determineGroup` followed by `checkGroup`).

  All proofs are complete and depend only on standard Lean 4 kernel axioms.
-/

namespace EnsNormFormal

-- ============================================================
-- Constants (matching src/ensip15/ensip15.zig & src/nf/nf.zig)
-- ============================================================

def DOT : Nat := 0x2E
def HYPHEN : Nat := 0x2D
def UNDERSCORE : Nat := 0x5F
def DOLLAR : Nat := 0x24

-- ============================================================
-- 1. Label Splitting & Joining (mirrors src/ensip15/utils.zig)
-- ============================================================

/-- Split a non-empty codepoint sequence on ASCII dot (0x2E).
    Always returns a non-empty list of dot-free labels. -/
def splitNonEmpty : List Nat → List (List Nat)
  | [] => [[]]
  | c :: cs =>
    if c == DOT then
      [] :: splitNonEmpty cs
    else
      match splitNonEmpty cs with
      | [] => [[c]]
      | l :: ls => (c :: l) :: ls

/-- Split an ENS name on ASCII dot (0x2E), matching `utils.split`:
    empty input yields `[]`; non-empty input yields `1 + (# of '.')` labels. -/
def splitLabels : List Nat → List (List Nat)
  | [] => []
  | c :: cs => splitNonEmpty (c :: cs)

/-- Join labels with ASCII dot (0x2E), matching `utils.join`. -/
def joinLabels : List (List Nat) → List Nat
  | [] => []
  | [l] => l
  | l :: l2 :: ls => l ++ [DOT] ++ joinLabels (l2 :: ls)

theorem splitLabels_nil : splitLabels [] = [] := rfl

theorem joinLabels_nil : joinLabels [] = [] := rfl

theorem splitNonEmpty_ne_nil (s : List Nat) : splitNonEmpty s ≠ [] := by
  induction s with
  | nil => simp [splitNonEmpty]
  | cons c cs ih =>
    unfold splitNonEmpty
    split
    · simp
    · cases h : splitNonEmpty cs with
      | nil => exact False.elim (ih h)
      | cons l ls => simp

theorem splitNonEmpty_no_dot (s : List Nat) : ∀ l ∈ splitNonEmpty s, DOT ∉ l := by
  induction s with
  | nil =>
    intro l hl
    simp [splitNonEmpty] at hl
    subst hl
    simp
  | cons c cs ih =>
    intro l hl
    unfold splitNonEmpty at hl
    split at hl
    · rename_i hdot
      simp at hl
      rcases hl with rfl | hl'
      · simp
      · exact ih l hl'
    · rename_i hndot
      have hc : c ≠ DOT := by simpa using hndot
      cases hsplit : splitNonEmpty cs with
      | nil => exact False.elim (splitNonEmpty_ne_nil cs hsplit)
      | cons hd tl =>
        rw [hsplit] at hl
        simp at hl
        rcases hl with rfl | hl'
        · have hhd : DOT ∉ hd := ih hd (by rw [hsplit]; simp)
          intro hmem
          simp at hmem
          rcases hmem with hEq | hIn
          · exact hc hEq.symm
          · exact hhd hIn
        · exact ih l (by rw [hsplit]; simp [hl'])

/-- Every label produced by `splitLabels` is strictly dot-free. -/
theorem splitLabels_no_dot (s : List Nat) : ∀ l ∈ splitLabels s, DOT ∉ l := by
  cases s with
  | nil =>
    intro l hl
    simp [splitLabels] at hl
  | cons c cs =>
    exact splitNonEmpty_no_dot (c :: cs)

theorem splitNonEmpty_length (s : List Nat) :
    (splitNonEmpty s).length = 1 + (s.filter (fun c => c == DOT)).length := by
  induction s with
  | nil => simp [splitNonEmpty]
  | cons c cs ih =>
    unfold splitNonEmpty
    split
    · rename_i hdot
      simp [List.filter, hdot, ih]
      omega
    · rename_i hndot
      have hfalse : (c == DOT) = false := by
        cases h : (c == DOT)
        · rfl
        · exact False.elim (hndot h)
      cases hsplit : splitNonEmpty cs with
      | nil => exact False.elim (splitNonEmpty_ne_nil cs hsplit)
      | cons hd tl =>
        rw [hsplit] at ih
        simp [List.filter, hfalse] at ih ⊢
        omega

/-- Dot-boundary count soundness: a non-empty name splits into `1 + count('.')` labels. -/
theorem splitLabels_length (s : List Nat) (hne : s ≠ []) :
    (splitLabels s).length = 1 + (s.filter (fun c => c == DOT)).length := by
  cases s with
  | nil => exact False.elim (hne rfl)
  | cons c cs => exact splitNonEmpty_length (c :: cs)

theorem joinLabels_cons_cons (l1 l2 : List Nat) (ls : List (List Nat)) :
    joinLabels (l1 :: l2 :: ls) = l1 ++ [DOT] ++ joinLabels (l2 :: ls) := rfl

theorem joinLabels_splitNonEmpty (s : List Nat) : joinLabels (splitNonEmpty s) = s := by
  induction s with
  | nil => simp [splitNonEmpty, joinLabels]
  | cons c cs ih =>
    unfold splitNonEmpty
    split
    · rename_i hdot
      have hc : c = DOT := by simpa using hdot
      cases hsplit : splitNonEmpty cs with
      | nil => exact False.elim (splitNonEmpty_ne_nil cs hsplit)
      | cons hd tl =>
        rw [hsplit] at ih
        simp [joinLabels, hc, ih]
    · cases hsplit : splitNonEmpty cs with
      | nil => exact False.elim (splitNonEmpty_ne_nil cs hsplit)
      | cons hd tl =>
        rw [hsplit] at ih
        cases tl with
        | nil =>
          simp [joinLabels] at ih ⊢
          exact ih
        | cons hd2 tl2 =>
          simp [joinLabels] at ih ⊢
          exact ih

/-- Left-inverse roundtrip: joining the split labels always reconstructs the exact input. -/
theorem joinLabels_splitLabels (s : List Nat) : joinLabels (splitLabels s) = s := by
  cases s with
  | nil => rfl
  | cons c cs => exact joinLabels_splitNonEmpty (c :: cs)

private theorem splitNonEmpty_append_dot (l rest : List Nat) (hndot : DOT ∉ l) :
    splitNonEmpty (l ++ [DOT] ++ rest) = l :: splitNonEmpty rest := by
  induction l with
  | nil =>
    simp [splitNonEmpty]
  | cons c cs ih =>
    have hc : c ≠ DOT := by
      intro hEq
      apply hndot
      simp [hEq]
    have hcs : DOT ∉ cs := by
      intro hmem
      apply hndot
      simp [hmem]
    have hneq : (c == DOT) = false := beq_false_of_ne hc
    have hrec := ih hcs
    simp only [List.cons_append]
    rw [show splitNonEmpty (c :: (cs ++ [DOT] ++ rest)) =
        if (c == DOT) then [] :: splitNonEmpty (cs ++ [DOT] ++ rest)
        else match splitNonEmpty (cs ++ [DOT] ++ rest) with
          | [] => [[c]]
          | l :: ls => (c :: l) :: ls from rfl]
    rw [hneq, ite_eq_right Bool.false_ne_true, hrec]

private theorem splitNonEmpty_no_dot_single (l : List Nat) (hndot : DOT ∉ l) :
    splitNonEmpty l = [l] := by
  induction l with
  | nil => rfl
  | cons c cs ih =>
    have hc : c ≠ DOT := by
      intro hEq
      apply hndot
      simp [hEq]
    have hcs : DOT ∉ cs := by
      intro hmem
      apply hndot
      simp [hmem]
    have hneq : (c == DOT) = false := beq_false_of_ne hc
    have hrec := ih hcs
    unfold splitNonEmpty
    simp [hneq, hrec]

theorem splitNonEmpty_joinLabels (ls : List (List Nat)) (hne : ls ≠ [])
    (hndot : ∀ l ∈ ls, DOT ∉ l) :
    splitNonEmpty (joinLabels ls) = ls := by
  induction ls with
  | nil => exact False.elim (hne rfl)
  | cons l rest ih =>
    cases rest with
    | nil =>
      simp only [joinLabels]
      exact splitNonEmpty_no_dot_single l (hndot l (by simp))
    | cons l2 rest2 =>
      rw [joinLabels_cons_cons]
      have hl : DOT ∉ l := hndot l (by simp)
      rw [splitNonEmpty_append_dot l (joinLabels (l2 :: rest2)) hl]
      congr 1
      apply ih (by simp)
      intro x hx
      exact hndot x (by simp [hx])

/-- Right-inverse roundtrip: splitting joined dot-free non-empty labels recovers the exact labels.
    Note: for a single empty label `[[]]`, `joinLabels [[]] = []`, whereas `splitLabels [] = []`.
    Excluding empty labels (which ENSIP-15 rejects via `EmptyLabel`) yields a strict bijection. -/
theorem splitLabels_joinLabels (ls : List (List Nat)) (hne : ls ≠ [])
    (hnonempty : ∀ l ∈ ls, l ≠ []) (hndot : ∀ l ∈ ls, DOT ∉ l) :
    splitLabels (joinLabels ls) = ls := by
  cases ls with
  | nil => exact False.elim (hne rfl)
  | cons l rest =>
    have hjl_ne : joinLabels (l :: rest) ≠ [] := by
      cases rest with
      | nil =>
        simp only [joinLabels]
        exact hnonempty l (by simp)
      | cons l2 rest2 =>
        rw [joinLabels_cons_cons]
        intro h
        have hlen := congrArg List.length h
        simp at hlen
    cases hjl : joinLabels (l :: rest) with
    | nil => exact False.elim (hjl_ne hjl)
    | cons c cs =>
      simp only [splitLabels]
      rw [← hjl]
      exact splitNonEmpty_joinLabels (l :: rest) (by simp) hndot

-- ============================================================
-- 2. ASCII Lowercasing & Separator Preservation
-- ============================================================

/-- Lowercase ASCII uppercase letters A..Z (0x41..0x5A) to a..z (0x61..0x7A). -/
def asciiLower (c : Nat) : Nat :=
  if 0x41 ≤ c ∧ c ≤ 0x5A then c + 0x20 else c

/-- Valid normalized ASCII ENS label codepoints: `[a-z0-9$_-]`. -/
def isValidAsciiNormalizedChar (c : Nat) : Bool :=
  (0x61 ≤ c ∧ c ≤ 0x7A) || (0x30 ≤ c ∧ c ≤ 0x39) || c == HYPHEN || c == UNDERSCORE ||
    c == DOLLAR

theorem asciiLower_idempotent (c : Nat) : asciiLower (asciiLower c) = asciiLower c := by
  unfold asciiLower
  split
  · split <;> omega
  · rfl

theorem asciiLower_preserves_dot (c : Nat) : asciiLower c = DOT ↔ c = DOT := by
  unfold asciiLower DOT
  split <;> omega

theorem asciiLower_preserves_hyphen (c : Nat) : asciiLower c = HYPHEN ↔ c = HYPHEN := by
  unfold asciiLower HYPHEN
  split <;> omega

theorem asciiLower_preserves_underscore (c : Nat) : asciiLower c = UNDERSCORE ↔ c = UNDERSCORE := by
  unfold asciiLower UNDERSCORE
  split <;> omega

theorem asciiLower_no_uppercase (c : Nat) : ¬(0x41 ≤ asciiLower c ∧ asciiLower c ≤ 0x5A) := by
  unfold asciiLower
  split <;> omega

theorem asciiLower_map_idempotent (xs : List Nat) :
    (xs.map asciiLower).map asciiLower = xs.map asciiLower := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    simp [asciiLower_idempotent, ih]

theorem validAsciiNormalizedChar_fixed (c : Nat) (h : isValidAsciiNormalizedChar c = true) :
    asciiLower c = c := by
  unfold isValidAsciiNormalizedChar HYPHEN UNDERSCORE DOLLAR at h
  unfold asciiLower
  split
  · exfalso
    simp at h
    omega
  · rfl

theorem validAsciiNormalizedChar_ne_dot (c : Nat) (h : isValidAsciiNormalizedChar c = true) :
    c ≠ DOT := by
  unfold isValidAsciiNormalizedChar HYPHEN UNDERSCORE DOLLAR at h
  unfold DOT
  simp at h
  omega

-- ============================================================
-- 3. ENSIP-15 Label Validators (mirrors src/ensip15/ensip15.zig)
-- ============================================================

/-- Mirrors `Ensip15.checkLeadingUnderscore`: underscores may only appear as a prefix. -/
def checkLeadingUnderscoreAux (allowed : Bool) : List Nat → Bool
  | [] => true
  | c :: cs =>
    if allowed then
      if c != UNDERSCORE then checkLeadingUnderscoreAux false cs
      else checkLeadingUnderscoreAux true cs
    else
      if c == UNDERSCORE then false
      else checkLeadingUnderscoreAux false cs

def checkLeadingUnderscore (cps : List Nat) : Bool :=
  checkLeadingUnderscoreAux true cps

private theorem checkLeadingUnderscoreAux_false_iff (cps : List Nat) :
    checkLeadingUnderscoreAux false cps = true ↔ UNDERSCORE ∉ cps := by
  induction cps with
  | nil => simp [checkLeadingUnderscoreAux]
  | cons c cs ih =>
    unfold checkLeadingUnderscoreAux
    by_cases hc : c == UNDERSCORE
    · have heq : c = UNDERSCORE := by simpa using hc
      simp [heq]
    · have hne : c ≠ UNDERSCORE := by simpa using hc
      simp [hc, ih, Ne.symm hne]

/-- Soundness & completeness of `checkLeadingUnderscore`:
    accepted iff there is no non-underscore preceding an underscore (`/^_*[^_]*$/`). -/
theorem checkLeadingUnderscore_iff (cps : List Nat) :
    checkLeadingUnderscore cps = true ↔
      ∀ (i j : Nat) (hi : i < cps.length) (hj : j < cps.length),
        i < j → cps[i] ≠ UNDERSCORE → cps[j] ≠ UNDERSCORE := by
  unfold checkLeadingUnderscore
  induction cps with
  | nil =>
    simp [checkLeadingUnderscoreAux]
  | cons c cs ih =>
    unfold checkLeadingUnderscoreAux
    by_cases hc : c == UNDERSCORE
    · have heq : c = UNDERSCORE := by simpa using hc
      have hne_false : (c != UNDERSCORE) = false := by simp [heq]
      simp only [ite_true, hne_false, Bool.false_eq_true, ite_false]
      rw [ih]
      constructor
      · intro h i j hi hj hij hci
        cases i with
        | zero =>
          simp [heq] at hci
        | succ i' =>
          cases j with
          | zero => omega
          | succ j' =>
            exact h i' j' (Nat.lt_of_succ_lt_succ hi) (Nat.lt_of_succ_lt_succ hj)
              (Nat.lt_of_succ_lt_succ hij) hci
      · intro h i j hi hj hij hci
        exact h (i + 1) (j + 1) (Nat.succ_lt_succ hi) (Nat.succ_lt_succ hj)
          (Nat.succ_lt_succ hij) hci
    · have hne : c ≠ UNDERSCORE := by simpa using hc
      have hne_true : (c != UNDERSCORE) = true := by simp [hne]
      simp only [ite_true, hne_true]
      rw [checkLeadingUnderscoreAux_false_iff]
      constructor
      · intro hnot i j hi hj hij _hci
        cases j with
        | zero => omega
        | succ j' =>
          intro hEq
          apply hnot
          have hmem : cs[j']'(Nat.lt_of_succ_lt_succ hj) ∈ cs := List.getElem_mem _
          have hEq' : cs[j']'(Nat.lt_of_succ_lt_succ hj) = UNDERSCORE := hEq
          rw [← hEq']
          exact hmem
      · intro h hmem
        rcases List.getElem_of_mem hmem with ⟨j', hj', hval⟩
        exact h 0 (j' + 1) (by simp) (Nat.succ_lt_succ hj') (Nat.zero_lt_succ j') hne hval

/-- Mirrors `Ensip15.checkLabelExtension`: positions 2 and 3 cannot both be `-`. -/
def checkLabelExtension : List Nat → Bool
  | _ :: _ :: c2 :: c3 :: _ => !(c2 == HYPHEN && c3 == HYPHEN)
  | _ => true

theorem checkLabelExtension_short_ok (cps : List Nat) (h : cps.length < 4) :
    checkLabelExtension cps = true := by
  match cps with
  | [] | [_] | [_, _] | [_, _, _] => rfl
  | _ :: _ :: _ :: _ :: _ => simp at h; omega

theorem checkLabelExtension_iff (cps : List Nat) :
    checkLabelExtension cps = true ↔
      ¬(∃ (h : 3 < cps.length), cps[2]'(by omega) = HYPHEN ∧ cps[3]'h = HYPHEN) := by
  match cps with
  | [] | [_] | [_, _] | [_, _, _] =>
    simp [checkLabelExtension]
  | c0 :: c1 :: c2 :: c3 :: rest =>
    simp only [checkLabelExtension]
    by_cases h2 : c2 = HYPHEN <;> by_cases h3 : c3 = HYPHEN <;> simp [h2, h3]

/-- Mirrors `Ensip15.checkFenced`: fenced characters cannot appear at the start,
    at the end, or adjacent to each other. ENSIP-15 fences U+2019, U+2044, and
    U+30FB; ZWJ is handled by emoji sequences, not by this rule. -/
def checkFencedAux (isFenced : Nat → Bool) (prevFenced : Bool) : List Nat → Bool
  | [] => !prevFenced
  | c :: cs =>
    if isFenced c then
      if prevFenced then false
      else checkFencedAux isFenced true cs
    else
      checkFencedAux isFenced false cs

def checkFenced (isFenced : Nat → Bool) : List Nat → Bool
  | [] => true
  | c :: cs =>
    if isFenced c then false
    else checkFencedAux isFenced false cs

/-- The ENSIP-15 fenced set, used by the concrete examples below. -/
private def isEnsip15Fenced (cp : Nat) : Bool :=
  cp == 0x2019 || cp == 0x2044 || cp == 0x30FB

example : ([0x2019, 0x2044, 0x30FB] : List Nat).all (fun f =>
    checkFenced isEnsip15Fenced [0x61, f, 0x62] &&
    !checkFenced isEnsip15Fenced [f, 0x61] &&
    !checkFenced isEnsip15Fenced [0x61, f] &&
    !checkFenced isEnsip15Fenced [0x61, f, f, 0x62]) = true := rfl

/-- Fenced characters cannot appear at position 0 of a label. -/
theorem checkFenced_no_leading (isFenced : Nat → Bool) (c : Nat) (cs : List Nat)
    (h : checkFenced isFenced (c :: cs) = true) : isFenced c = false := by
  unfold checkFenced at h
  cases hf : isFenced c with
  | false => rfl
  | true => simp [hf] at h

private theorem checkFencedAux_no_trailing (isFenced : Nat → Bool) (prev : Bool)
    (xs : List Nat) (last : Nat)
    (h : checkFencedAux isFenced prev (xs ++ [last]) = true) :
    isFenced last = false := by
  induction xs generalizing prev with
  | nil =>
    simp only [List.nil_append, checkFencedAux] at h
    cases hf : isFenced last with
    | false => rfl
    | true =>
      cases prev <;> simp [hf] at h
  | cons x xs ih =>
    simp only [List.cons_append] at h
    unfold checkFencedAux at h
    cases hx : isFenced x with
    | true =>
      cases prev with
      | true => simp [hx] at h
      | false =>
        simp [hx] at h
        exact ih true h
    | false =>
      simp [hx] at h
      exact ih false h

/-- Fenced characters cannot appear at the end of a label. -/
theorem checkFenced_no_trailing (isFenced : Nat → Bool) (xs : List Nat) (last : Nat)
    (h : checkFenced isFenced (xs ++ [last]) = true) : isFenced last = false := by
  cases xs with
  | nil => exact checkFenced_no_leading isFenced last [] h
  | cons c cs =>
    simp only [List.cons_append] at h
    unfold checkFenced at h
    cases hc : isFenced c with
    | true => simp [hc] at h
    | false =>
      simp [hc] at h
      exact checkFencedAux_no_trailing isFenced false cs last h

private theorem checkFencedAux_no_adjacent (isFenced : Nat → Bool) (prev : Bool)
    (pre : List Nat) (a b : Nat) (post : List Nat)
    (h : checkFencedAux isFenced prev (pre ++ a :: b :: post) = true) :
    ¬(isFenced a = true ∧ isFenced b = true) := by
  induction pre generalizing prev with
  | nil =>
    intro ⟨ha, hb⟩
    simp only [List.nil_append] at h
    unfold checkFencedAux at h
    cases prev with
    | true => simp [ha] at h
    | false =>
      simp [ha] at h
      unfold checkFencedAux at h
      simp [hb] at h
  | cons x xs ih =>
    simp only [List.cons_append] at h
    unfold checkFencedAux at h
    cases hx : isFenced x with
    | true =>
      cases prev with
      | true => simp [hx] at h
      | false =>
        simp [hx] at h
        exact ih true h
    | false =>
      simp [hx] at h
      exact ih false h

/-- Two fenced characters cannot appear adjacent anywhere in a label. -/
theorem checkFenced_no_adjacent (isFenced : Nat → Bool)
    (pre : List Nat) (a b : Nat) (post : List Nat)
    (h : checkFenced isFenced (pre ++ a :: b :: post) = true) :
    ¬(isFenced a = true ∧ isFenced b = true) := by
  cases pre with
  | nil =>
    intro ⟨ha, _⟩
    have := checkFenced_no_leading isFenced a (b :: post) h
    rw [ha] at this
    cases this
  | cons c cs =>
    simp only [List.cons_append] at h
    unfold checkFenced at h
    cases hc : isFenced c with
    | true => simp [hc] at h
    | false =>
      simp [hc] at h
      exact checkFencedAux_no_adjacent isFenced false cs a b post h

-- ============================================================
-- 4. Compositional Name Normalization & Idempotence
-- ============================================================

def mapOption {α β : Type} (f : α → Option β) : List α → Option (List β)
  | [] => some []
  | x :: xs =>
    match f x, mapOption f xs with
    | some y, some ys => some (y :: ys)
    | _, _ => none

theorem mapOption_length {α β : Type} (f : α → Option β) (xs : List α) (ys : List β)
    (h : mapOption f xs = some ys) : ys.length = xs.length := by
  induction xs generalizing ys with
  | nil =>
    simp [mapOption] at h
    subst h
    rfl
  | cons x xs ih =>
    unfold mapOption at h
    cases hx : f x with
    | none => simp [hx] at h
    | some y =>
      cases hxs : mapOption f xs with
      | none => simp [hx, hxs] at h
      | some ys' =>
        simp [hx, hxs] at h
        subst h
        simp [ih ys' hxs]

theorem mapOption_mem {α β : Type} (f : α → Option β) (xs : List α) (ys : List β)
    (h : mapOption f xs = some ys) :
    ∀ y ∈ ys, ∃ x ∈ xs, f x = some y := by
  induction xs generalizing ys with
  | nil =>
    simp [mapOption] at h
    subst h
    intro y hy
    simp at hy
  | cons x xs ih =>
    unfold mapOption at h
    cases hx : f x with
    | none => simp [hx] at h
    | some y0 =>
      cases hxs : mapOption f xs with
      | none => simp [hx, hxs] at h
      | some ys' =>
        simp [hx, hxs] at h
        subst h
        intro y hy
        simp at hy
        rcases hy with rfl | hy'
        · exact ⟨x, by simp, hx⟩
        · rcases ih ys' hxs y hy' with ⟨x', hx', hfx'⟩
          exact ⟨x', by simp [hx'], hfx'⟩

theorem mapOption_idempotent {α : Type} (f : α → Option α)
    (hidem : ∀ x y, f x = some y → f y = some y)
    (xs ys : List α) (h : mapOption f xs = some ys) :
    mapOption f ys = some ys := by
  induction xs generalizing ys with
  | nil =>
    simp [mapOption] at h
    subst h
    rfl
  | cons x xs ih =>
    unfold mapOption at h
    cases hx : f x with
    | none => simp [hx] at h
    | some y0 =>
      cases hxs : mapOption f xs with
      | none => simp [hx, hxs] at h
      | some ys' =>
        simp [hx, hxs] at h
        subst h
        unfold mapOption
        rw [hidem x y0 hx, ih ys' hxs]

/-- General ENSIP-15 name normalization pipeline:
    split by '.', normalize each label independently, join with '.'. -/
def normalizeName (normLabel : List Nat → Option (List Nat)) (name : List Nat) :
    Option (List Nat) :=
  match mapOption normLabel (splitLabels name) with
  | some normalized => some (joinLabels normalized)
  | none => none

/-- General ENSIP-15 pipeline idempotence theorem:
    if a per-label normalizer produces non-empty dot-free outputs and is idempotent
    on its outputs, then full ENS name normalization is idempotent and preserves
    label count. -/
theorem normalizeName_idempotent
    (normLabel : List Nat → Option (List Nat))
    (hnonempty : ∀ l l', normLabel l = some l' → l' ≠ [])
    (hndot : ∀ l l', normLabel l = some l' → DOT ∉ l')
    (hidem : ∀ l l', normLabel l = some l' → normLabel l' = some l')
    (name out : List Nat)
    (h : normalizeName normLabel name = some out) :
    normalizeName normLabel out = some out ∧
      (splitLabels out).length = (splitLabels name).length := by
  unfold normalizeName at h
  cases hm : mapOption normLabel (splitLabels name) with
  | none => simp [hm] at h
  | some nlabels =>
    simp [hm] at h
    subst h
    have hlen := mapOption_length normLabel (splitLabels name) nlabels hm
    cases nlabels with
    | nil =>
      simp [joinLabels, normalizeName, splitLabels, mapOption, hlen]
    | cons nl rest =>
      have hne_each : ∀ y ∈ nl :: rest, y ≠ [] := by
        intro y hy
        rcases mapOption_mem normLabel (splitLabels name) (nl :: rest) hm y hy with ⟨x, _, hfx⟩
        exact hnonempty x y hfx
      have hndot_each : ∀ y ∈ nl :: rest, DOT ∉ y := by
        intro y hy
        rcases mapOption_mem normLabel (splitLabels name) (nl :: rest) hm y hy with ⟨x, _, hfx⟩
        exact hndot x y hfx
      have hsplit : splitLabels (joinLabels (nl :: rest)) = nl :: rest :=
        splitLabels_joinLabels (nl :: rest) (by simp) hne_each hndot_each
      have hmap2 : mapOption normLabel (nl :: rest) = some (nl :: rest) :=
        mapOption_idempotent normLabel hidem (splitLabels name) (nl :: rest) hm
      constructor
      · unfold normalizeName
        rw [hsplit, hmap2]
      · rw [hsplit, hlen]

/-- Concrete ENSIP-15 ASCII label normalizer (mirrors `Ensip15.normalize` ASCII fast-path).
    `none` means rejected or outside this submodel: ENSIP-15 maps `'` (U+0027) to
    non-ASCII `’` (U+2019), which is not modeled here. -/
def normalizeAsciiLabel (label : List Nat) : Option (List Nat) :=
  let lowered := label.map asciiLower
  if lowered.isEmpty then none
  else if !(lowered.all isValidAsciiNormalizedChar) then none
  else if !(checkLeadingUnderscore lowered) then none
  else if !(checkLabelExtension lowered) then none
  else some lowered

def normalizeAsciiName (name : List Nat) : Option (List Nat) :=
  normalizeName normalizeAsciiLabel name

-- `$.eth` is already normalized.
example : normalizeAsciiName [0x24, 0x2E, 0x65, 0x74, 0x68] =
    some [0x24, 0x2E, 0x65, 0x74, 0x68] := rfl

theorem normalizeAsciiLabel_nonempty (l l' : List Nat)
    (h : normalizeAsciiLabel l = some l') : l' ≠ [] := by
  unfold normalizeAsciiLabel at h
  dsimp only at h
  split at h
  · cases h
  · split at h
    · cases h
    · split at h
      · cases h
      · split at h
        · cases h
        · rename_i hne _ _ _
          simp at h
          subst h
          intro hemp
          simp [hemp] at hne

theorem normalizeAsciiLabel_chars_valid (l l' : List Nat)
    (h : normalizeAsciiLabel l = some l') :
    ∀ c ∈ l', isValidAsciiNormalizedChar c = true := by
  unfold normalizeAsciiLabel at h
  dsimp only at h
  split at h
  · cases h
  · split at h
    · cases h
    · split at h
      · cases h
      · split at h
        · cases h
        · rename_i _ hall _ _
          simp at h
          subst h
          simpa using hall

theorem normalizeAsciiLabel_no_dot (l l' : List Nat)
    (h : normalizeAsciiLabel l = some l') : DOT ∉ l' := by
  intro hdot
  exact validAsciiNormalizedChar_ne_dot DOT (normalizeAsciiLabel_chars_valid l l' h DOT hdot) rfl

theorem normalizeAsciiLabel_chars_fixed (l l' : List Nat)
    (h : normalizeAsciiLabel l = some l') :
    ∀ c ∈ l', asciiLower c = c := by
  intro c hc
  exact validAsciiNormalizedChar_fixed c (normalizeAsciiLabel_chars_valid l l' h c hc)

theorem normalizeAsciiLabel_idempotent (l l' : List Nat)
    (h : normalizeAsciiLabel l = some l') : normalizeAsciiLabel l' = some l' := by
  unfold normalizeAsciiLabel at h
  dsimp only at h
  split at h
  · cases h
  · split at h
    · cases h
    · split at h
      · cases h
      · split at h
        · cases h
        · rename_i h1 h2 h3 h4
          simp at h
          subst h
          have h2' : (l.map asciiLower).all isValidAsciiNormalizedChar = true := by
            simpa using h2
          unfold normalizeAsciiLabel
          dsimp only
          rw [asciiLower_map_idempotent]
          simp [h1, h2', h3, h4]

/-- Concrete ASCII ENSIP-15 normalization is idempotent and preserves dot boundaries. -/
theorem normalizeAsciiName_idempotent (name out : List Nat)
    (h : normalizeAsciiName name = some out) :
    normalizeAsciiName out = some out ∧
      (splitLabels out).length = (splitLabels name).length :=
  normalizeName_idempotent normalizeAsciiLabel
    normalizeAsciiLabel_nonempty
    normalizeAsciiLabel_no_dot
    normalizeAsciiLabel_idempotent
    name out h

-- ============================================================
-- 6. Early script selection and the membership pass in checkGroup
-- ============================================================

/-- The Zig selector returns immediately when a single group survives.
    It does not examine the remaining input in that case. Both empty
    intersection errors are represented by none. -/
def determineGroup (groups : List (Nat → Bool)) : List Nat → Option (Nat → Bool)
  | [] => groups.head?
  | cp :: rest =>
    let surviving := groups.filter (fun g => g cp)
    if surviving.length ≤ 1 then surviving.head? else determineGroup surviving rest

theorem determineGroup_mem (groups : List (Nat → Bool)) (unique : List Nat)
    (g : Nat → Bool) (h : determineGroup groups unique = some g) : g ∈ groups := by
  induction unique generalizing groups with
  | nil => exact List.mem_of_head? h
  | cons cp rest ih =>
    simp only [determineGroup] at h
    have hm : g ∈ groups.filter (fun f => f cp) := by
      split at h
      · exact List.mem_of_head? h
      · exact ih _ h
    exact (List.mem_filter.mp hm).1

/-- The membership loop in checkGroup visits all non-emoji characters,
    even if determineGroup stopped at the first unique character. -/
def checkedGroup (groups : List (Nat → Bool)) (unique chars : List Nat) : Option (Nat → Bool) :=
  match determineGroup groups unique with
  | none => none
  | some g => if chars.all g then some g else none

/-- A selected candidate survives exactly when it accepts every character. -/
theorem checkedGroup_iff (groups : List (Nat → Bool)) (unique chars : List Nat)
    (g : Nat → Bool) :
    checkedGroup groups unique chars = some g ↔
      determineGroup groups unique = some g ∧ ∀ cp ∈ chars, g cp = true := by
  constructor
  · intro h
    unfold checkedGroup at h
    split at h
    · contradiction
    · rename_i candidate selected
      split at h
      · rename_i accepted
        cases h
        exact ⟨selected, List.all_eq_true.mp accepted⟩
      · contradiction
  · rintro ⟨selected, accepted⟩
    simp [checkedGroup, selected, List.all_eq_true.mpr accepted]

theorem checkedGroup_sound (groups : List (Nat → Bool)) (unique chars : List Nat)
    (g : Nat → Bool) (h : checkedGroup groups unique chars = some g) :
    g ∈ groups ∧ ∀ cp ∈ chars, g cp = true := by
  obtain ⟨selected, accepted⟩ := (checkedGroup_iff groups unique chars g).mp h
  exact ⟨determineGroup_mem groups unique g selected, accepted⟩

private def firstOnly (cp : Nat) : Bool := cp == 1
private def secondOnly (cp : Nat) : Bool := cp == 2

/-- The unexamined suffix can invalidate a unique candidate. -/
theorem early_candidate_rejected :
    determineGroup [firstOnly, secondOnly] [1, 2] = some firstOnly ∧
    checkedGroup [firstOnly, secondOnly] [1, 2] [1, 1, 2] = none := by
  exact ⟨rfl, rfl⟩

example : checkedGroup [firstOnly, secondOnly] [1] [1, 1] = some firstOnly := rfl

end EnsNormFormal

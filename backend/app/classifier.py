"""Smart problem classification + emergency detection (English and Telugu keywords).

This is a fast, deterministic first pass. It is deliberately independent of the LLM so that
emergency guidance and category suggestions still work if the LLM API is down or unconfigured.
"""
import re
from dataclasses import dataclass
from typing import Dict, List, Optional

KEYWORDS: Dict[str, List[str]] = {
    "plumbing": [
        "pipe", "tap", "faucet", "drain", "drainage", "clog", "clogged", "blocked", "toilet",
        "flush", "sink", "leak", "leaking", "leakage", "drip", "dripping", "overflow", "sewage",
        "basin", "shower", "commode", "washbasin", "flush tank", "water closet",
        "కుళాయి", "పైపు", "లీక్", "డ్రైనేజీ", "టాయిలెట్", "సింక్",
    ],
    "electrical": [
        "electric", "electrical", "electricity", "power cut", "no power", "switch", "socket",
        "wire", "wiring", "fuse", "mcb", "breaker", "bulb", "light", "tube light", "fan",
        "short circuit", "spark", "sparking", "voltage", "inverter", "tripping", "trips",
        "కరెంట్", "విద్యుత్", "స్విచ్", "బల్బు", "ఫ్యాన్", "వైరింగ్", "కరెంటు",
    ],
    "water_supply": [
        "no water", "water supply", "water tank", "motor", "pump", "low pressure",
        "water pressure", "overhead tank", "borewell", "sump", "water not coming",
        "tank overflow", "dirty water", "muddy water", "water smell",
        "నీళ్ళు రావడం లేదు", "నీళ్లు రావడం లేదు", "నీటి సరఫరా", "నీరు రావడం", "ట్యాంక్", "మోటార్",
    ],
    "appliance": [
        "refrigerator", "fridge", "washing machine", "air conditioner", "ac", "microwave",
        "oven", "geyser", "water heater", "tv", "television", "mixer", "induction", "stove",
        "chimney", "cooler", "heater", "ఫ్రిజ్", "వాషింగ్ మెషిన్", "ఏసీ", "గీజర్",
    ],
    "general_repair": [
        "door", "lock", "window", "paint", "wall", "crack", "ceiling", "seepage", "tile",
        "floor", "cupboard", "furniture", "carpenter", "hinge", "latch", "key", "balcony",
        "termite", "pest", "cockroach", "తలుపు", "తాళం", "కిటికీ", "గోడ", "పెయింట్",
    ],
}

# Compile once. ASCII keywords match on word boundaries (allowing simple plural/verb endings);
# Telugu keywords use plain substring matching.
_PATTERNS: Dict[str, List[re.Pattern]] = {}
for _cat, _words in KEYWORDS.items():
    _compiled = []
    for _w in _words:
        if _w.isascii():
            _compiled.append(re.compile(rf"\b{re.escape(_w)}(?:s|es|ed|ing)?\b", re.IGNORECASE))
        else:
            _compiled.append(re.compile(re.escape(_w)))
    _PATTERNS[_cat] = _compiled

EMERGENCY_PATTERNS: Dict[str, re.Pattern] = {
    "gas_leak": re.compile(
        r"gas\s*(leak|smell|leaking)|smell(s|ing)?\s*(of\s*)?gas|\blpg\b|cylinder\s*(leak|fire)|"
        r"గ్యాస్\s*(లీక్|వాసన)",
        re.IGNORECASE,
    ),
    "fire": re.compile(
        r"\bfire\b|\bflames?\b|burning smell|smell of burning|\bsmoke\b|\bsmoking\b|"
        r"మంటలు|అగ్ని|పొగ",
        re.IGNORECASE,
    ),
    "electric_shock": re.compile(
        r"\bshock(ed)?\b|electrocut|\bsparks?\b|sparking|short circuit|live wire|exposed wire|"
        r"burnt wire|షాక్|స్పార్క్",
        re.IGNORECASE,
    ),
    "flooding": re.compile(
        r"\bflood(ed|ing)?\b|burst pipe|pipe burst|pipe (has )?burst|water everywhere|"
        r"ceiling (collapse|falling)|వరద|పైపు పగిలింది",
        re.IGNORECASE,
    ),
    "medical": re.compile(
        r"unconscious|heart attack|not breathing|bleeding heavily|collapsed|"
        r"స్పృహ తప్పి|గుండెపోటు",
        re.IGNORECASE,
    ),
}

EMERGENCY_DEFAULT_CATEGORY = {
    "gas_leak": "general_repair",
    "fire": "electrical",
    "electric_shock": "electrical",
    "flooding": "plumbing",
    "medical": None,
}

# Words that suggest the problem is beyond simple DIY troubleshooting.
_PRO_CUES = re.compile(
    r"burst|flood|spark|burn|short circuit|no power|wiring|crack|seepage|not working at all|"
    r"still|again|tried|won'?t (start|work)|completely|broken|damaged|smell|"
    r"మళ్ళీ|పనిచేయడం లేదు|పగిలి",
    re.IGNORECASE,
)


@dataclass
class Classification:
    category: Optional[str]
    confidence: float
    emergency_type: Optional[str]
    needs_professional: bool


def detect_emergency(text: str) -> Optional[str]:
    # Order matters: gas and medical are checked first as the most time-critical.
    for kind in ("gas_leak", "medical", "fire", "electric_shock", "flooding"):
        if EMERGENCY_PATTERNS[kind].search(text):
            return kind
    return None


def classify(text: str) -> Classification:
    text = text or ""
    scores: Dict[str, int] = {}
    for cat, patterns in _PATTERNS.items():
        score = 0
        for p in patterns:
            if p.search(text):
                # multi-word phrases are stronger evidence
                score += 2 if (" " in p.pattern or not p.pattern.isascii()) else 1
        if score:
            scores[cat] = score

    emergency = detect_emergency(text)
    category: Optional[str] = None
    confidence = 0.0
    if scores:
        category = max(scores, key=lambda c: scores[c])
        total = sum(scores.values())
        confidence = round(scores[category] / total, 2)
    elif emergency:
        category = EMERGENCY_DEFAULT_CATEGORY.get(emergency)
        confidence = 0.5 if category else 0.0

    if emergency and category is None:
        confidence = 0.0

    needs_pro = bool(emergency) or (category is not None and bool(_PRO_CUES.search(text)))
    return Classification(category, confidence, emergency, needs_pro)

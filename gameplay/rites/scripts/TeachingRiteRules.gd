class_name TeachingRiteRules
extends SocialRiteRules

# Lezione (2026-10-16, richiesta utente — insegnamento orale, passo 2): rito culturale al Ceppo dell'insegnamento. Ai
# campi comuni dei riti sociali (raduno, attesa, durata, felicità e socialità, coesione) aggiunge la materia e i guadagni
# degli allievi, calcolati da TeachingRiteService. L'insegnante (organizzatore) è un adulto maturo o anziano
# (allowed_age_bands); gli allievi sono i convocati (SocialRiteRules.convoked_age_bands, solo CHILD).

# Skill insegnabile migliore minima dell'insegnante (scala 0-1000): sotto, non ha niente da insegnare.
@export var min_teach_skill: float = 100.0
# Materia della lezione (2026-10-17, richiesta utente — tradizione orale, non si sceglie): a caso, con probabilità uguali,
# tra le subject_choices skill insegnabili migliori dell'insegnante che arrivano almeno a min_teach_skill
# (TeachingRiteService.pick_subject).
@export var subject_choices: int = 3
# Skill che non si insegnano (si imparano vivendo: talk, feste). Rito insegnabile dal 2026-12-12 (richiesta utente).
@export var excluded_subjects: Array[String] = ["skill_social"]
# Guadagno nella materia per ogni allievo, uguale per tutti (2026-10-17): insegnante × gain_fraction × fattore della
# cognizione dell'insegnante (chiave "teach" di skill_action_effects.tres), intero, tra min_gain e max_gain; nessuno se
# l'allievo ne sa già quanto l'insegnante.
@export var gain_fraction: float = 0.01
@export var min_gain: int = 1
@export var max_gain: int = 10
# Cognizione in più per ogni allievo presente a fine lezione.
@export var cognition_gain: float = 1.0
# Cognizione in più per l'insegnante a ogni lezione tenuta (2026-11-14, richiesta utente — spiegando si impara).
@export var teacher_cognition_gain: float = 1.0
# Punti d'influenza culturale all'edificio (InfluenceService.add_points): base + per ogni allievo presente.
@export var influence_points_base: float = 5.0
@export var influence_points_per_student: float = 1.0
# Valore culturale del villaggio dell'edificio (Village.add_influence_value, come village_religion_gain dei riti religiosi;
# solo con un villaggio che ha un centro): base + per ogni allievo presente.
@export var village_culture_gain: float = 1.0
@export var village_culture_gain_per_student: float = 0.2

@export_group("Inspiration")
# Idea dell'insegnante a fine lezione (2026-11-14, richiesta utente — "le domande dei bambini", InspirationService):
# base + per ogni allievo presente + quota della Cognizione dell'insegnante (su SKILL_MAX), al massimo max.
# 1 allievo e Cognizione 0 = 50%, 3 allievi = 70%, 6 allievi = 90%.
@export var inspiration_base_chance: float = 0.4
@export var inspiration_chance_per_student: float = 0.1
@export var inspiration_cognition_chance: float = 0.5
@export var inspiration_max_chance: float = 0.9

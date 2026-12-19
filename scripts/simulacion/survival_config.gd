class_name SurvivalConfig
extends Resource

## Parametros centralizados de jugabilidad. No representan un modelo fisiologico clinico.

@export_group("Estado inicial")
@export_range(0.0, 100.0, 0.1) var initial_stamina: float = 100.0
@export_range(0.0, 100.0, 0.1) var initial_hydration: float = 70.0
@export_range(0.0, 100.0, 0.1) var initial_energy: float = 75.0
@export_range(0.0, 100.0, 0.1) var initial_fatigue: float = 0.0
@export_range(1.0, 100.0, 0.1) var max_stat_value: float = 100.0

@export_group("Inventario")
@export_range(1, 12, 1) var inventory_slots: int = 6
@export_range(0.1, 50.0, 0.1) var max_carried_weight_kg: float = 8.0

@export_group("Desgaste por metro efectivo")
@export var stamina_drain_per_meter: float = 0.45
@export var slope_stamina_factor_per_percent: float = 0.04
@export var hydration_drain_per_meter: float = 0.025
@export var energy_drain_per_meter: float = 0.02
@export var fatigue_gain_per_meter: float = 0.03

@export_group("Descanso explicito")
@export var rest_stamina_recovery_per_sec: float = 6.5
@export var rest_fatigue_recovery_per_sec: float = 4.0

@export_group("Peso transportado")
@export_range(0.0, 0.9, 0.01) var weight_speed_penalty_at_max: float = 0.35
@export_range(0.0, 2.0, 0.01) var weight_consumption_increase_at_max: float = 0.60

@export_group("Resistencia baja")
@export_range(0.0, 100.0, 0.1) var exhaustion_stamina_threshold: float = 15.0
@export_range(0.1, 1.0, 0.01) var exhaustion_speed_multiplier: float = 0.6

@export_group("Avisos")
@export_range(0.0, 100.0, 0.1) var low_hydration_warning: float = 25.0
@export_range(0.0, 100.0, 0.1) var low_energy_warning: float = 25.0

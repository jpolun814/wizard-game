#ifndef Q_RECOGNIZER_NATIVE_H
#define Q_RECOGNIZER_NATIVE_H

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/string.hpp>

#include <cstdint>
#include <vector>

namespace godot {

// Native C++ implementation of the $Q point-cloud recognizer hot loop (matching
// scripts/gesture/q_recognizer.gd). Templates are copied once into contiguous
// memory so each recognize_cloud() call crosses the GDScript boundary once.
class QRecognizerNative : public RefCounted {
	GDCLASS(QRecognizerNative, RefCounted);

private:
	struct Point {
		float x;
		float y;
	};

	struct Cell {
		int32_t x;
		int32_t y;
	};

	struct CloudData {
		String name;
		std::vector<Point> points;
		std::vector<int32_t> places;
		std::vector<int32_t> lut;
		std::vector<Cell> cells;
	};

	std::vector<CloudData> _templates;

	static int32_t nearest_cell(const std::vector<Cell> &p_cells, const Cell &p_cell);
	static void lower_bound(
		const CloudData &p_from,
		const CloudData &p_to,
		std::vector<int32_t> *p_to_lut,
		int p_step,
		std::vector<double> &r_bound
	);
	static double cloud_distance(
		const std::vector<Point> &p_from,
		const std::vector<Point> &p_to,
		int p_start,
		double p_so_far
	);
	static double cloud_match(
		const CloudData &p_candidate,
		std::vector<int32_t> &p_candidate_lut,
		const CloudData &p_template,
		double p_so_far
	);

protected:
	static void _bind_methods();

public:
	void clear_templates();
	void add_template(
		const String &p_name,
		const PackedVector2Array &p_points,
		const PackedInt32Array &p_places,
		const PackedInt32Array &p_lut,
		const PackedInt32Array &p_cells_x,
		const PackedInt32Array &p_cells_y
	);
	Dictionary recognize_cloud(
		const PackedVector2Array &p_points,
		const PackedInt32Array &p_places,
		const PackedInt32Array &p_lut,
		const PackedInt32Array &p_cells_x,
		const PackedInt32Array &p_cells_y,
		const Array &p_accepted
	) const;
};

} // namespace godot

#endif // Q_RECOGNIZER_NATIVE_H

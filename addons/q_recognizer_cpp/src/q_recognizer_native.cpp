#include "q_recognizer_native.h"

#include <godot_cpp/core/class_db.hpp>

#include <algorithm>
#include <cmath>
#include <limits>

using namespace godot;

void QRecognizerNative::_bind_methods() {
	ClassDB::bind_method(D_METHOD("clear_templates"), &QRecognizerNative::clear_templates);
	ClassDB::bind_method(
		D_METHOD("add_template", "name", "points", "places", "lut", "cells_x", "cells_y"),
		&QRecognizerNative::add_template
	);
	ClassDB::bind_method(
		D_METHOD("recognize_cloud", "points", "places", "lut", "cells_x", "cells_y", "accepted"),
		&QRecognizerNative::recognize_cloud
	);
}

void QRecognizerNative::clear_templates() {
	_templates.clear();
}

void QRecognizerNative::add_template(
	const String &p_name,
	const PackedVector2Array &p_points,
	const PackedInt32Array &p_places,
	const PackedInt32Array &p_lut,
	const PackedInt32Array &p_cells_x,
	const PackedInt32Array &p_cells_y
) {
	CloudData data;
	data.name = p_name;

	const int64_t n = p_points.size();
	data.points.resize(n);
	for (int64_t i = 0; i < n; ++i) {
		const Vector2 v = p_points[i];
		data.points[i] = { v.x, v.y };
	}

	const int64_t np = p_places.size();
	data.places.resize(np);
	for (int64_t i = 0; i < np; ++i) {
		data.places[i] = p_places[i];
	}

	const int64_t nl = p_lut.size();
	data.lut.resize(nl);
	for (int64_t i = 0; i < nl; ++i) {
		data.lut[i] = p_lut[i];
	}

	const int64_t nc = std::min(p_cells_x.size(), p_cells_y.size());
	data.cells.resize(nc);
	for (int64_t i = 0; i < nc; ++i) {
		data.cells[i] = { p_cells_x[i], p_cells_y[i] };
	}

	_templates.push_back(std::move(data));
}

int32_t QRecognizerNative::nearest_cell(const std::vector<Cell> &p_cells, const Cell &p_cell) {
	int32_t best = std::numeric_limits<int32_t>::max();
	int32_t found = 0;
	for (size_t i = 0; i < p_cells.size(); ++i) {
		const int32_t dx = p_cells[i].x - p_cell.x;
		const int32_t dy = p_cells[i].y - p_cell.y;
		const int32_t d = dx * dx + dy * dy;
		if (d < best) {
			best = d;
			found = static_cast<int32_t>(i);
		}
	}
	return found;
}

void QRecognizerNative::lower_bound(
	const CloudData &p_from,
	const CloudData &p_to,
	std::vector<int32_t> *p_to_lut,
	int p_step,
	std::vector<double> &r_bound
) {
	const int n = static_cast<int>(p_from.points.size());
	const std::vector<int32_t> &lut = p_to_lut != nullptr ? *p_to_lut : p_to.lut;

	std::vector<double> summed(n, 0.0);
	double sum = 0.0;
	double first = 0.0;
	for (int i = 0; i < n; ++i) {
		const int32_t at = p_from.places[i];
		int32_t near = lut[at];
		if (near < 0) {
			near = nearest_cell(p_to.cells, p_from.cells[i]);
			if (p_to_lut != nullptr) {
				(*p_to_lut)[at] = near;
			}
		}
		const double dx = static_cast<double>(p_from.points[i].x) - static_cast<double>(p_to.points[near].x);
		const double dy = static_cast<double>(p_from.points[i].y) - static_cast<double>(p_to.points[near].y);
		const double d = dx * dx + dy * dy;
		sum += d;
		summed[i] = sum;
		first += static_cast<double>(n - i) * d;
	}

	r_bound.clear();
	r_bound.push_back(first);
	for (int i = p_step; i < n; i += p_step) {
		r_bound.push_back(first + static_cast<double>(i) * sum - static_cast<double>(n) * summed[i - 1]);
	}
}

double QRecognizerNative::cloud_distance(
	const std::vector<Point> &p_from,
	const std::vector<Point> &p_to,
	int p_start,
	double p_so_far
) {
	const int n = static_cast<int>(p_from.size());
	// Stack buffer avoids heap allocation in the hot loop (n == 32 for $Q).
	Point stack_unmatched[64];
	std::vector<Point> heap_unmatched;
	Point *unmatched = stack_unmatched;
	if (n > 64) {
		heap_unmatched = p_to;
		unmatched = heap_unmatched.data();
	} else {
		for (int k = 0; k < n; ++k) {
			unmatched[k] = p_to[k];
		}
	}

	int i = p_start;
	int weight = n;
	double sum = 0.0;
	while (true) {
		const Point pt = p_from[i];
		int nearest = 0;
		double dx0 = static_cast<double>(pt.x) - static_cast<double>(unmatched[0].x);
		double dy0 = static_cast<double>(pt.y) - static_cast<double>(unmatched[0].y);
		double best = dx0 * dx0 + dy0 * dy0;
		for (int j = 1; j < weight; ++j) {
			const double dx = static_cast<double>(pt.x) - static_cast<double>(unmatched[j].x);
			const double dy = static_cast<double>(pt.y) - static_cast<double>(unmatched[j].y);
			const double d = dx * dx + dy * dy;
			if (d < best) {
				best = d;
				nearest = j;
			}
		}
		// Keep unmatched order identical to GDScript remove_at (first of equals wins).
		for (int j = nearest; j < weight - 1; ++j) {
			unmatched[j] = unmatched[j + 1];
		}
		sum += static_cast<double>(weight) * best;
		if (sum >= p_so_far) {
			return sum;
		}
		--weight;
		i = (i + 1) % n;
		if (i == p_start) {
			break;
		}
	}
	return sum;
}

double QRecognizerNative::cloud_match(
	const CloudData &p_candidate,
	std::vector<int32_t> &p_candidate_lut,
	const CloudData &p_template,
	double p_so_far
) {
	const int n = static_cast<int>(p_candidate.points.size());
	const int step = std::max(1, static_cast<int>(std::sqrt(static_cast<double>(n))));
	std::vector<double> bound_there;
	std::vector<double> bound_back;
	lower_bound(p_candidate, p_template, nullptr, step, bound_there);
	lower_bound(p_template, p_candidate, &p_candidate_lut, step, bound_back);

	int j = 0;
	for (int i = 0; i < n; i += step) {
		if (bound_there[j] < p_so_far) {
			p_so_far = std::min(p_so_far, cloud_distance(p_candidate.points, p_template.points, i, p_so_far));
		}
		if (bound_back[j] < p_so_far) {
			p_so_far = std::min(p_so_far, cloud_distance(p_template.points, p_candidate.points, i, p_so_far));
		}
		++j;
	}
	return p_so_far;
}

Dictionary QRecognizerNative::recognize_cloud(
	const PackedVector2Array &p_points,
	const PackedInt32Array &p_places,
	const PackedInt32Array &p_lut,
	const PackedInt32Array &p_cells_x,
	const PackedInt32Array &p_cells_y,
	const Array &p_accepted
) const {
	Dictionary result;
	const int64_t n = p_points.size();
	if (n == 0 || _templates.empty()) {
		result["name"] = String("");
		result["score"] = 0.0;
		return result;
	}

	CloudData candidate;
	candidate.points.resize(n);
	for (int64_t i = 0; i < n; ++i) {
		const Vector2 v = p_points[i];
		candidate.points[i] = { v.x, v.y };
	}
	const int64_t np = p_places.size();
	candidate.places.resize(np);
	for (int64_t i = 0; i < np; ++i) {
		candidate.places[i] = p_places[i];
	}
	std::vector<int32_t> candidate_lut(p_lut.size());
	for (int64_t i = 0; i < p_lut.size(); ++i) {
		candidate_lut[i] = p_lut[i];
	}
	bool had_missing_lut = false;
	for (int32_t v : candidate_lut) {
		if (v < 0) {
			had_missing_lut = true;
			break;
		}
	}
	const int64_t nc = std::min(p_cells_x.size(), p_cells_y.size());
	candidate.cells.resize(nc);
	for (int64_t i = 0; i < nc; ++i) {
		candidate.cells[i] = { p_cells_x[i], p_cells_y[i] };
	}

	const bool check_accepted = !p_accepted.is_empty();
	double best = std::numeric_limits<double>::infinity();
	String found("");

	for (const CloudData &tmpl : _templates) {
		if (check_accepted && !p_accepted.has(tmpl.name)) {
			continue;
		}
		const double d = cloud_match(candidate, candidate_lut, tmpl, best);
		if (d < best) {
			best = d;
			found = tmpl.name;
		}
	}

	if (had_missing_lut) {
		PackedInt32Array out_lut;
		out_lut.resize(static_cast<int64_t>(candidate_lut.size()));
		for (size_t i = 0; i < candidate_lut.size(); ++i) {
			out_lut.set(static_cast<int64_t>(i), candidate_lut[i]);
		}
		result["lut"] = out_lut;
	}

	if (found.is_empty()) {
		result["name"] = String("");
		result["score"] = 0.0;
		return result;
	}
	result["name"] = found;
	result["score"] = best > 1.0 ? 1.0 / best : 1.0;
	return result;
}

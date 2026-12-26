// Marks the triangles of a soup that can be seen from outside it; districts.py builds and runs it.
// Input: uint32 count, float32 up[3], float32 corners[count * 9]. Output: one byte per triangle.
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <thread>
#include <vector>

static const int DIRECTIONS = 128;
// Sight lines may dip this far below level, so the underside of a cornice counts as seen.
static const float LOWEST = -0.05f;
static const float CORNER_PULL = 0.7f;
static const float LIFT = 0.001f;
static const int LEAF = 4;
static const int BATCH = 2048;

struct Vec {
	float x, y, z;
	Vec operator+(Vec v) const { return {x + v.x, y + v.y, z + v.z}; }
	Vec operator-(Vec v) const { return {x - v.x, y - v.y, z - v.z}; }
	Vec operator*(float f) const { return {x * f, y * f, z * f}; }
	float dot(Vec v) const { return x * v.x + y * v.y + z * v.z; }
	Vec cross(Vec v) const { return {y * v.z - z * v.y, z * v.x - x * v.z, x * v.y - y * v.x}; }
	Vec unit() const { return *this * (1.0f / std::sqrt(std::max(1e-20f, dot(*this)))); }
	float axis(int i) const { return i == 0 ? x : (i == 1 ? y : z); }
};

struct Triangle {
	Vec a, b, c;
	Vec centre() const { return (a + b + c) * (1.0f / 3.0f); }
};

// A leaf holds triangles [first, last) of the order; a branch holds its two children.
struct Node {
	Vec low, high;
	int left, right;
	bool leaf;
};

static std::vector<Triangle> triangles;
static std::vector<int> order;
static std::vector<Node> nodes;

static int build(int first, int last)
{
	Node node;
	node.low = {1e30f, 1e30f, 1e30f};
	node.high = {-1e30f, -1e30f, -1e30f};
	for (int i = first; i < last; i++) {
		for (Vec p : {triangles[order[i]].a, triangles[order[i]].b, triangles[order[i]].c}) {
			node.low = {std::min(node.low.x, p.x), std::min(node.low.y, p.y), std::min(node.low.z, p.z)};
			node.high = {std::max(node.high.x, p.x), std::max(node.high.y, p.y), std::max(node.high.z, p.z)};
		}
	}
	int index = int(nodes.size());
	nodes.push_back(node);
	node.leaf = last - first <= LEAF;
	node.left = first;
	node.right = last;
	if (!node.leaf) {
		Vec size = node.high - node.low;
		int axis = size.x > size.y ? (size.x > size.z ? 0 : 2) : (size.y > size.z ? 1 : 2);
		int middle = (first + last) / 2;
		std::nth_element(order.begin() + first, order.begin() + middle, order.begin() + last,
			[axis](int a, int b) {
				return triangles[a].centre().axis(axis) < triangles[b].centre().axis(axis);
			});
		node.left = build(first, middle);
		node.right = build(middle, last);
	}
	nodes[index] = node;
	return index;
}

static bool crosses_box(const Node &node, Vec from, Vec inverse)
{
	float near = 0.0f, far = 1e30f;
	for (int i = 0; i < 3; i++) {
		float a = (node.low.axis(i) - from.axis(i)) * inverse.axis(i);
		float b = (node.high.axis(i) - from.axis(i)) * inverse.axis(i);
		near = std::max(near, std::min(a, b));
		far = std::min(far, std::max(a, b));
	}
	return near <= far;
}

static bool crosses_triangle(const Triangle &t, Vec from, Vec along)
{
	Vec ab = t.b - t.a, ac = t.c - t.a;
	Vec p = along.cross(ac);
	float det = ab.dot(p);
	if (std::fabs(det) < 1e-12f)
		return false;
	Vec s = from - t.a;
	float u = s.dot(p) / det;
	if (u < 0.0f || u > 1.0f)
		return false;
	Vec q = s.cross(ab);
	float v = along.dot(q) / det;
	if (v < 0.0f || u + v > 1.0f)
		return false;
	return ac.dot(q) / det > 0.0f;
}

// Whether anything but the triangle itself stands on the half line from a point.
static bool is_blocked(Vec from, Vec along, int self)
{
	Vec inverse = {1.0f / along.x, 1.0f / along.y, 1.0f / along.z};
	int stack[64];
	int depth = 0;
	stack[depth++] = 0;
	while (depth > 0) {
		const Node &node = nodes[stack[--depth]];
		if (!crosses_box(node, from, inverse))
			continue;
		if (!node.leaf) {
			stack[depth++] = node.left;
			stack[depth++] = node.right;
			continue;
		}
		for (int i = node.left; i < node.right; i++)
			if (order[i] != self && crosses_triangle(triangles[order[i]], from, along))
				return true;
	}
	return false;
}

static std::vector<Vec> sight_lines(Vec up)
{
	Vec side = (std::fabs(up.x) < 0.9f ? Vec{1, 0, 0} : Vec{0, 1, 0}).cross(up).unit();
	Vec ahead = up.cross(side);
	std::vector<Vec> lines;
	for (int i = 0; i < DIRECTIONS; i++) {
		float height = LOWEST + (1.0f - LOWEST) * (i + 0.5f) / DIRECTIONS;
		float reach = std::sqrt(std::max(0.0f, 1.0f - height * height));
		float turn = 2.399963f * i;
		Vec line = side * (reach * std::cos(turn)) + ahead * (reach * std::sin(turn)) + up * height;
		// A line along an axis would divide by zero in the box test.
		lines.push_back((line + Vec{1e-6f, 2e-6f, 3e-6f}).unit());
	}
	return lines;
}

static bool is_seen(int index, const std::vector<Vec> &lines)
{
	const Triangle &t = triangles[index];
	Vec centre = t.centre();
	Vec spots[4] = {
		centre,
		t.a * CORNER_PULL + centre * (1.0f - CORNER_PULL),
		t.b * CORNER_PULL + centre * (1.0f - CORNER_PULL),
		t.c * CORNER_PULL + centre * (1.0f - CORNER_PULL),
	};
	for (Vec line : lines)
		for (Vec spot : spots)
			if (!is_blocked(spot + line * LIFT, line, index))
				return true;
	return false;
}

int main(int argc, char **argv)
{
	if (argc != 3)
		return 2;
	FILE *in = std::fopen(argv[1], "rb");
	uint32_t count = 0;
	Vec up;
	if (!in || std::fread(&count, 4, 1, in) != 1 || std::fread(&up, 12, 1, in) != 1)
		return 1;
	triangles.resize(count);
	if (std::fread(triangles.data(), sizeof(Triangle), count, in) != count)
		return 1;
	std::fclose(in);
	order.resize(count);
	for (uint32_t i = 0; i < count; i++)
		order[i] = int(i);
	nodes.reserve(count);
	build(0, int(count));

	std::vector<Vec> lines = sight_lines(up.unit());
	std::vector<unsigned char> seen(count);
	std::atomic<int> next(0);
	auto work = [&]() {
		for (int first = next.fetch_add(BATCH); first < int(count); first = next.fetch_add(BATCH))
			for (int i = first; i < std::min(first + BATCH, int(count)); i++)
				seen[i] = is_seen(i, lines);
	};
	std::vector<std::thread> crew;
	for (unsigned i = 0; i < std::max(1u, std::thread::hardware_concurrency()); i++)
		crew.emplace_back(work);
	for (std::thread &worker : crew)
		worker.join();

	FILE *out = std::fopen(argv[2], "wb");
	if (!out || std::fwrite(seen.data(), 1, count, out) != count)
		return 1;
	std::fclose(out);
	return 0;
}

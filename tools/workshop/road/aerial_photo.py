"""What the aerial photo of IGN shows and BD TOPO does not say, or says wrongly; places in Lambert-93 (m).

Mostly the middle of the road where BD TOPO draws two carriageways although there is a single one, with paint and small
islands between its two directions: road/medians.py lays them, signs/medians.py paints them. Each is a drawing, made of
(kind, corner, corner…). A corner is (metres from the place where BD TOPO parts the carriageways, share of the half
width of the median): 1 on the left of those who drive towards Briançon, -1 on their right.
"""

from typing import NamedTuple

# surfaces; an island is higher than the road
HATCHED, SPARSELY_HATCHED, PAVED, LAWN = "hatched", "sparsely hatched", "paved island", "island with a lawn"
# lines; arrows of the lane for turning left, for those who drive towards Briançon (out) and towards Grenoble (back)
SOLID, DASHED, ARROWS_OUT, ARROWS_BACK = "solid", "dashed", "arrows out", "arrows back"
ISLANDS = PAVED, LAWN

LANE = 3.2  # usual width of a lane beside a median (m)


class Place(NamedTuple):
    near: tuple  # any place on the carriageway towards Briançon
    drawing: tuple
    lane: float = LANE
    most_apart: float = 99.0  # between the axes of the carriageways, where BD TOPO draws one of them too far away (m)
    widths: tuple = ()  # (metres, width of the roadway), where those of BD TOPO are wrong


MEDIANS = (
    Place(  # km 16.1, along the Romanche
        near=(916854, 6446652),
        lane=3.6,
        drawing=((SPARSELY_HATCHED, (0, -1), (0, 1), (387, 1), (387, -1)),),
    ),
    Place(  # km 18.9
        near=(917383, 6444365),
        drawing=(
            (HATCHED, (0, -1), (0, 1), (279, 1), (282, -1)),
            (DASHED, (283, 1), (362, 1)),
            (DASHED, (283, -1), (314, -1)),
            (SOLID, (314, -1), (344, -1)),
            (ARROWS_BACK, (318, 0), (342, 0)),
            (HATCHED, (344, -1), (365, 1), (504, 1), (504, -1)),
        ),
    ),
    Place(  # km 21.7
        near=(919428, 6442826),
        lane=3.4,
        drawing=(
            (HATCHED, (0, -1), (0, 1), (229, 1), (216, -1)),
            (DASHED, (230, 1), (276, 1)),
            (DASHED, (218, -1), (262, -1)),
            (ARROWS_BACK, (260, 0)),
            (HATCHED, (263, -1), (277, 1), (324, 1), (324, -1)),
        ),
    ),
    Place(  # km 30.9
        near=(926852, 6445993),
        lane=3.7,
        drawing=(
            (HATCHED, (0, -1), (0, 1), (60, 1), (60, -1)),
            (PAVED, (61, -1), (61, 1), (134, 1), (126, -1)),
            (SOLID, (134, 1), (181, 1)),
            (DASHED, (181, 1), (192, 1)),
            (DASHED, (128, -1), (192, -1)),
            (ARROWS_OUT, (147, 0), (176, 0)),
            (PAVED, (193, -1), (193, 1), (263, 1), (263, -1)),
            (HATCHED, (264, -1), (264, 1), (390, 1), (390, -1)),
        ),
    ),
    Place(  # km 34.1
        near=(928711, 6448292),
        lane=3.4,
        drawing=(
            (HATCHED, (0, -1), (0, 1), (91, 1), (83, -1)),
            (SOLID, (91, 1), (122, 1)),
            (DASHED, (122, 1), (138, 1)),
            (DASHED, (88, -1), (134, -1)),
            (ARROWS_OUT, (101, 0), (120, 0)),
            (HATCHED, (136, -1), (139, 1), (198, 1), (198, -1)),
        ),
    ),
    Place(  # km 35.2
        near=(929501, 6448926),
        drawing=(
            (HATCHED, (0, -1), (0, 1), (25, 1), (25, -1)),
            (PAVED, (26, -1), (26, 1), (53, 1), (53, -1)),
            (DASHED, (56, 1), (106, 1)),
            (DASHED, (56, -1), (70, -1)),
            (SOLID, (71, -1), (92, -1)),
            (ARROWS_BACK, (87, 0)),
            (HATCHED, (92, -1), (113, 1), (113, -1)),
            (PAVED, (114, -1), (114, 1), (137, 1), (137, -1)),
            (HATCHED, (138, -1), (138, 1), (150, 1), (150, -1)),
        ),
    ),
    Place(  # km 35.8
        near=(930079, 6449290),
        drawing=(
            (HATCHED, (0, -1), (0, 1), (44, 1), (44, -1)),
            (PAVED, (46, -1), (46, 1), (155, 1), (155, 0.2), (115, 0.2), (86, -1)),
            (DASHED, (90, -1), (178, -1)),
            (DASHED, (157, 1), (227, 1)),
            (ARROWS_BACK, (181, 0.35), (204, 0.35)),
            (PAVED, (179, -1), (179, -0.2), (206, -0.2), (231, 1), (320, 1), (320, -1)),
            (HATCHED, (321, -1), (321, 1), (363, 1), (363, -1)),
        ),
    ),
    Place(  # km 42.5
        near=(936245, 6450633),
        drawing=(
            (HATCHED, (0, -1), (0, 1), (97, 1), (105, -1)),
            (DASHED, (98, 1), (134, 1)),
            (DASHED, (106, -1), (117, -1)),
            (ARROWS_BACK, (119, 0)),
            (SOLID, (117, -1), (147, 1), (232, 1)),
            (DASHED, (135, -1), (253, -1)),
            (DASHED, (232, 1), (248, 1)),
            (ARROWS_OUT, (154, 0), (179, 0), (204, 0), (220, 0), (236, 0)),
            (HATCHED, (256, -1), (249, 1), (354, 1), (354, -1)),
        ),
    ),
    Place(  # km 44.5
        near=(936678, 6448768),
        lane=3.4,
        drawing=(
            (HATCHED, (0, -1), (0, 1), (33, 1), (33, -1)),
            (PAVED, (34, -1), (34, 1), (53, 1), (58, -1)),
            (PAVED, (57, 1), (64, -1), (69, -1), (69, 1)),
            (DASHED, (70, 1), (79, 1)),
            (DASHED, (70, -1), (84, -1)),
            (PAVED, (80, 1), (86, -1), (109, -1), (114, 0), (123, 0), (123, 1)),
            (DASHED, (111, -1), (132, -1)),
            (ARROWS_OUT, (120, -0.5)),
            (DASHED, (127, 1), (135, 1)),
            (PAVED, (133, -1), (138, 1), (149, 1), (149, -1)),
            (HATCHED, (150, -1), (150, 1), (180, 1), (180, -1)),
        ),
    ),
    Place(  # km 45.4
        near=(936865, 6447967),
        lane=4.0,
        drawing=(
            (HATCHED, (0, -1), (0, 1), (36, 1), (36, -1)),
            (PAVED, (37, -1), (37, 1), (68, 1), (63, 0.1), (50, 0.1)),
            (DASHED, (39, -1), (89, -1)),
            (ARROWS_OUT, (62, -0.45)),
            (DASHED, (70, 1), (80, 1)),
            (PAVED, (80, 1), (90, -1), (115, -1), (115, 1)),
            (HATCHED, (116, -1), (116, 1), (150, 1), (150, -1)),
        ),
    ),
    Place(  # km 47.4
        near=(937501, 6445882),
        lane=3.9,
        drawing=(
            (HATCHED, (0, -1), (0, 1), (9, 1), (9, -1)),
            (PAVED, (10, -1), (10, 1), (125, 1), (125, 0), (85, 0), (60, -1)),
            (DASHED, (62, -1), (154, -1)),
            (ARROWS_OUT, (91, -0.5), (117, -0.5)),
            (DASHED, (127, 1), (236, 1)),
            (PAVED, (156, 0), (156, -1), (316, -1), (316, 1), (243, 1), (210, 0)),
            (ARROWS_BACK, (160, 0.5), (202, 0.5)),
            (HATCHED, (317, -1), (317, 1), (325, 1), (325, -1)),
            (DASHED, (326, 1), (342, 1)),
            (DASHED, (326, -1), (342, -1)),
            (HATCHED, (343, -1), (343, 1), (495, 1), (495, -1)),
        ),
    ),
    Place(  # km 48.1
        near=(937790, 6445394),
        most_apart=7.0,
        drawing=(
            (HATCHED, (0, -1), (0, 1), (33, 1), (33, -1)),
            (PAVED, (34, -1), (34, 1), (69, 1), (69, -1)),
            (HATCHED, (70, -1), (70, 1), (84, 1), (72, -1)),
            (SOLID, (84, 1), (115, 1)),
            (DASHED, (116, 1), (182, 1)),
            (DASHED, (74, -1), (133, -1)),
            (ARROWS_OUT, (93, 0), (113.5, 0)),
            (SOLID, (134, -1), (172, -1)),
            (ARROWS_BACK, (138.5, 0), (160, 0)),
            (PAVED, (173, -1), (184, 1), (205, 1), (205, -1)),
            (HATCHED, (206, -1), (206, 1), (270, 1), (270, -1)),
        ),
    ),
    Place(  # km 54.4
        near=(941875, 6441273),
        drawing=(
            (HATCHED, (0, -1), (0, 1), (79, 1), (79, -1)),
            (DASHED, (81, 1), (133, 1)),
            (DASHED, (81, -1), (105, -1)),
            (ARROWS_BACK, (110, 0)),
            (SOLID, (105, -1), (118, -1), (135, 1), (171, 1)),
        ),
    ),
    Place(  # km 58.5
        near=(944229, 6442528),
        lane=3.8,
        drawing=(
            (HATCHED, (0, -1), (0, 1), (76, 1), (76, -1)),
            (DASHED, (78, 1), (94, 1)),
            (DASHED, (78, -1), (126, -1)),
            (HATCHED, (95, 1), (93, -1), (101, -1), (107, 1)),
            (SOLID, (107, 1), (120, 1)),
            (DASHED, (120, 1), (128, 1)),
            (HATCHED, (126, -1), (129, 1), (198, 1), (198, -1)),
        ),
    ),
    Place(  # km 60.8, Le Freney-d'Oisans
        near=(946089, 6443342),
        widths=(
            (0, 5.8),
            (30, 7.4),
            (55, 9.0),
            (75, 8.6),
            (95, 7.3),
            (125, 6.2),
            (150, 6.2),
            (165, 8.0),
            (205, 8.2),
            (246, 5.8),
        ),
        drawing=(
            (HATCHED, (0, -1), (0, 1), (27, 1), (31, -1)),
            (DASHED, (28, 1), (62, 1)),
            (DASHED, (32, -1), (69, -1)),
            (ARROWS_OUT, (54, 0)),
            (HATCHED, (71, -1), (64, 1), (246, 1), (246, -1)),
        ),
    ),
    Place(  # km 100.2
        near=(975736, 6437397),
        drawing=(
            (HATCHED, (0, -1), (0, 1), (84, 1), (84, -1)),
            (DASHED, (88, 1), (140, 1)),
            (DASHED, (86, -1), (91, -1)),
            (SOLID, (92, -1), (130, -1)),
            (ARROWS_BACK, (95, 0), (126, 0)),
            (HATCHED, (131, -1), (142, 1), (198, 1), (198, -1)),
        ),
    ),
    Place(  # km 106.5, before Villeneuve
        near=(980559, 6433982),
        drawing=(
            (HATCHED, (0, -1), (0, 1), (21, 1), (21, -1)),
            (PAVED, (22, -1), (22, 1), (51, 1), (51, -1)),
            (LAWN, (51, -1), (51, 1), (93, 1), (93, -0.7), (84, -1)),
            (PAVED, (93, -0.7), (93, 1), (113, 1)),
            (SOLID, (113, 1), (162, 1)),
            (DASHED, (162, 1), (175, 1)),
            (DASHED, (86, -1), (183, -1)),
            (ARROWS_OUT, (130, 0), (156, 0)),
            (HATCHED, (185, -1), (176, 1), (246, 1), (246, -1)),
        ),
    ),
    Place(  # km 107.5, Villeneuve: bridge over the Guisane
        near=(981349, 6433409),
        drawing=(
            (HATCHED, (0, -1), (0, 1), (48, 1), (63, -1)),
            (DASHED, (63, 1), (153, 1)),
            (DASHED, (63, -1), (153, -1)),
            (SOLID, (114, -1), (135, 1)),
            (ARROWS_BACK, (78, 0), (99, 0)),
            (ARROWS_OUT, (132, 0), (144, 0)),
            (HATCHED, (153, 1), (168, -1), (261, -1), (261, 1)),
        ),
    ),
    Place(  # km 109.0
        near=(982617, 6432760),
        drawing=(
            (HATCHED, (0, -1), (0, 1), (44, 1), (44, -1)),
            (PAVED, (45, -1), (45, 1), (66, 1), (78, -1)),
            (DASHED, (68, 1), (160, 1)),
            (DASHED, (80, -1), (92, -1)),
            (ARROWS_BACK, (98.5, 0.3), (129, 0.3)),
            (PAVED, (93, -1), (93, -0.3), (143, -0.3), (163, 1), (193, 1), (193, -1)),
            (HATCHED, (194, -1), (194, 1), (249, 1), (249, -1)),
        ),
    ),
    Place(  # km 109.3
        near=(982995, 6432492),
        drawing=(
            (HATCHED, (0, -1), (0, 1), (60, 1), (39, -1)),
            (SOLID, (60, 1), (90, 1)),
            (DASHED, (91, 1), (212, 1)),
            (DASHED, (41, -1), (112, -1)),
            (ARROWS_OUT, (67.5, 0), (89, 0)),
            (SOLID, (113, -1), (200, -1)),
            (ARROWS_BACK, (114, 0), (152, 0)),
            (PAVED, (200, -1), (213, 1), (232, 1), (232, 0.4), (218, -1)),
            (DASHED, (222, -1), (267, -1)),
            (DASHED, (241, 1), (267, 1)),
            (ARROWS_OUT, (242, 0), (253, 0)),
            (LAWN, (268, -1), (268, 1), (349, 1), (349, 0.2), (330, 0.2), (312, -1)),
            (DASHED, (316, -1), (364, -1)),
            (ARROWS_OUT, (332, -0.35), (348, -0.35)),
            (DASHED, (351, 1), (400, 1)),
            (LAWN, (366, -1), (366, -0.2), (384, -0.2), (402, 1), (439, 1), (439, -1)),
            (ARROWS_BACK, (368, 0.35), (382, 0.35)),
            (LAWN, (446, -1), (446, 1), (458, 1), (458, -1)),
            (HATCHED, (459, -1), (459, 1), (504, 1), (504, -1)),
        ),
    ),
    Place(  # km 113.5
        near=(985939, 6430120),
        drawing=(
            (HATCHED, (0, -1), (0, 1), (34, 1), (34, -1)),
            (PAVED, (35, -1), (35, 1), (48, 1), (48, -1)),
            (PAVED, (56, -1), (56, 1), (60, 1), (62, 0), (60, -1)),
            (DASHED, (63, 1), (101, 1)),
            (SOLID, (62, -1), (101, -1)),
            (ARROWS_BACK, (70.6, 0)),
            (PAVED, (101, 0), (104, 1), (112, 1), (112, -1), (104, -1)),
            (HATCHED, (113, -1), (113, 1), (126, 1), (126, -1)),
        ),
    ),
)

# BD TOPO opens these roads in one direction only
OPEN_BOTH_WAYS = ((929694, 6449157),)  # km 35.3 to 35.8


class PavedSides(NamedTuple):
    """A stretch of the route with pavements, although it is not lined with houses."""

    start: tuple
    end: tuple
    sides: tuple = (1, -1)  # 1: left of those who drive towards Briançon
    lamps: bool = False


PAVEMENTS = (
    PavedSides((980474, 6434071), (980629, 6433877), sides=(1,)),  # km 106.5: before Villeneuve
    PavedSides((980630, 6433875), (980751, 6433710)),  # its two bridges, up to the roundabout
    PavedSides((981233, 6433472), (981439, 6433317), lamps=True),  # km 107.5, the way out
    PavedSides((982796, 6432646), (983189, 6432332)),  # km 109.3
)

@test_throws ArgumentError Between(2, 1)
@test_throws ArgumentError Between(-1, 1)
@test DisciplinedSTL.checktimes(0.5, 2.5, 0:4) == [0.5, 1, 2, 2.5]

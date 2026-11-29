@test x(0.5) == [0.5] && x(2.5) == [2.5] && x(4) == [0]
@test_throws ArgumentError x(4.5)
@test_throws ArgumentError Signal([0, 0], [1 2])

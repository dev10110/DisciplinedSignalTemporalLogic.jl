@test x(0.5) == 0.5 && x(2.5) == 2.5 && x(4) == 0   # scalar signal: scalar values
@test Signal(0:4, [0 1 3 2 0])(0.5) == [0.5]          # 1 × K matrix: a 1-vector signal
@test_throws ArgumentError x(4.5)
@test_throws ArgumentError Signal([0, 0], [1, 2])
@test_throws ArgumentError Signal(0:2, [1, 2])

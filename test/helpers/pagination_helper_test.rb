require "test_helper"

class PaginationHelperTest < ActionView::TestCase
  include PaginationHelper

  test "lists every page when there are few enough" do
    assert_equal (1..9).to_a, page_window(1, 9)
  end

  test "keeps the first and last page around a window" do
    assert_equal [ 1, :gap, 18, 19, 20, 21, 22, :gap, 42 ], page_window(20, 42)
  end

  test "no gap appears where pages are contiguous" do
    assert_equal [ 1, 2, 3, 4, 5, 6, :gap, 42 ], page_window(4, 42)
    assert_equal [ 1, :gap, 37, 38, 39, 40, 41, 42 ], page_window(39, 42)
  end

  test "a single page needs no window" do
    assert_equal [ 1 ], page_window(1, 1)
  end
end

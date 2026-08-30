module PaginationHelper
  # Page numbers to render, with :gap standing in for a run of skipped pages.
  # Always keeps the first and last page, plus a window either side of the
  # current one: [1, :gap, 7, 8, 9, :gap, 42]
  def page_window(current, total, span: 2)
    return (1..total).to_a if total <= (span * 2) + 5

    window = ((current - span)..(current + span)).select { |page| page.between?(1, total) }
    pages = ([ 1 ] + window + [ total ]).uniq.sort

    pages.each_with_object([]) do |page, out|
      out << :gap if out.any? && page > out.last.to_i + 1
      out << page
    end
  end
end

module Trade
  module Print::Order
    extend ActiveSupport::Concern

    included do
      attribute :print_info, :json, default: {}

      after_create_commit :print_dine_prepare, if: -> { desk_id.present? && organ&.auto_prepare }
      after_save_commit :print_delivery_prepare, if: -> { desk_id.blank? && (paid_at.present? && paid_at_previously_was.blank?) }
      after_save_commit :send_to_print_info, if: -> { saved_change_to_print_info? }
    end

    def print_dine_prepare
      printer = organ.get_printer('prepare')
      if printer
        printer.inner_tasks.create(gid: to_gid.to_s, aim: 'dine_prepare')
      end
    end

    def print_delivery_prepare
      if organ
        printer = organ.get_printer('prepare')
        if printer&.dev_type_esc?
          printer.inner_tasks.create(gid: to_gid.to_s, aim: 'delivery_prepare')
        end
      end
    end

    def qrcode_show_url
      Rails.app.routes.url_for(
        controller: 'trade/orders',
        action: 'qrcode',
        id: id,
        host: organ.host
      )
    end

    def send_to_print_info
      broadcast_action_to(
        "print_info_#{organ_id}",
        action: :update,
        target: "print_info_#{id}",
        partial: 'trade/admin/desk/orders/_index/order_print_info',
        locals: { model: self }
      )
    end

    def to_esc(pr, aim: 'receipt')
      case aim
      when 'receipt'
        pr.text_big organ.name, align: 'center'
        pr.dash
        pr.text "#{self.class.human_attribute_name(:serial_str)}：#{serial_str}" if serial_str.present?
        pr.text "桌号：#{desk.name}" if desk
        pr.text "客户：#{client.name}" if client
        pr.text "联系人：#{contact.name}" if contact&.name.present?
        pr.dash
        cols = items.map do |item|
          [item.good_name, item.single_price.to_money.to_s, item.number.to_human, item.amount.to_money.to_s]
        end
        pr.table(headers: { '品名' => 14, '单价' => 7, '数量' => 5, '小计' => 7 }, cols: cols)
        pr.break_line
        pr.dash
        pr.text "#{self.class.human_attribute_name(:item_amount)}：#{item_amount.to_money.to_s}" if item_amount != amount
        pr.text "#{self.class.human_attribute_name(:adjust_amount)}：#{adjust_amount.to_money.to_s}" if adjust_amount.to_d != 0
        pr.text "#{self.class.human_attribute_name(:amount)}：#{amount.to_money.to_s}"
        pr.text "#{self.class.human_attribute_name(:payment_status)}：#{payment_status_i18n}"
        pr.break_line
        pr.qrcode(qrcode_show_url, align: 'center')
        organ.print_note.to_s.split("\n").each do |note|
          pr.text note
        end
        pr.text "#{created_at.to_fs(:wechat)}"
        pr.text "备注：#{note}" if note.present?
      when 'dine_prepare'  # 后厨分单
        items.where(dispatch: ['dine', 'fetch']).each do |item|
          pr.text '厨房备菜分单', align: 'center'
          pr.text_big item.desk.name, align: 'center' if item.desk
          pr.dash
          pr.table_big(headers: { '品名' => 24, '数量' => 12 }, cols: [[item.good_name, item.number.to_human]])
          pr.dash
          pr.text "#{self.class.human_attribute_name(:created_at)}：#{created_at.to_fs(:wechat)}"
          pr.break_line
        end
      when 'delivery_prepare'
        pr.text_big organ.name, align: 'center'
        pr.text '【外卖单】', align: 'center'
        pr.text "由【#{organ.provider.name}】配送" if organ.provider
        pr.text "订单编号：#{serial_long_str}"
        pr.dash
        pr.text_big "取餐号：#{serial_str}"
        pr.text_big "手机尾号：#{address.tel[-4..-1]}" if address&.tel
        pr.text_big address.detail if address
        pr.text_big "备注：#{note}" if note.present?
        pr.dash
        cols = items.where(dispatch: [nil, 'delivery']).map do |item|
          [item.good_name, item.number.to_human]
        end
        pr.table_big(headers: { '品名' => 24, '数量' => 12 }, cols: cols)
        pr.dash
        pr.text "#{self.class.human_attribute_name(:created_at)}：#{created_at.to_fs(:wechat)}"
        pr.qrcode(qrcode_show_url, align: 'center')
      when 'address'
        pr.bar(y: 0, height: 20)
        pr.qrcode(qrcode_show_url, y: 30, cell_width: 5, align: 'right')
        pr.text(serial_str, font: 'TSS32.BF2', x: 10, y:30)
        pr.bar(height: 3, width: 250)
        items.limit(3).each do |item|
          pr.text("#{item.good_name} x #{item.number}", x: 10)
        end
        pr.text(amount, x: 10)
        pr.bar(height: 3, width: 250)
        if address
          pr.text(address.contact_info, x: 10)
          pr.text(address.content, font: 'TSS16.BF2', x: 10)
        end
        if paid_at
          pr.text("#{paid_at.to_fs}", x: 10)
        end
      end
    end

    def pdf_content(pdf)
      pdf.text amount.to_s, size: 12
      pdf.text address.content if address
      pdf.text uuid
      pdf.bounding_box([pdf.bounds.right - 60, pdf.bounds.top], width: 60, height: 60) do
        pdf.image StringIO.new(qrcode_enter_png.to_blob), fit: [60, 60], position: :right, vposition: :top
      end
    end

    def qrcode_enter_png
      QrcodeUtil.code_png(qrcode_show_url, border_modules: 0, fill: 'pink')
    end

  end
end



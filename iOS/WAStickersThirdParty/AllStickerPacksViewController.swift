//
// Copyright (c) Meta Platforms, Inc. and affiliates.
// All rights reserved.
//
// This source code is licensed under the BSD-style license found in the
// LICENSE file in the root directory of this source tree.
//

import UIKit
import UniformTypeIdentifiers

class AllStickerPacksViewController: UIViewController {

    @IBOutlet private weak var stickerPacksTableView: UITableView!

    private var stickerPacks: [StickerPack] = []
    private var selectedIndex: IndexPath?
    private var chooseTrayForNewPack = false

    override func viewDidLoad() {
        super.viewDidLoad()
        if #available(iOS 11.0, *) {
            navigationItem.largeTitleDisplayMode = .automatic
        }
        navigationController?.navigationBar.shadowImage = UIImage()
        navigationController?.navigationBar.alpha = 0.0
        stickerPacksTableView.register(UINib(nibName: "StickerPackTableViewCell", bundle: nil), forCellReuseIdentifier: "StickerPackCell")
        stickerPacksTableView.tableFooterView = UIView()
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(libraryActions))
        navigationController?.navigationBar.alpha = 1.0
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        if let selectedIndex = selectedIndex {
            stickerPacksTableView.deselectRow(at: selectedIndex, animated: true)
        }
        fetchStickerPacks()
    }

    private func fetchStickerPacks() {
        do {
            stickerPacks = try StickerLibrary.shared.packs()
            stickerPacksTableView.reloadData()
        } catch { showError(error) }
    }

    private func showError(_ error: Error) {
        let alert = UIAlertController(title: "Errore", message: error.localizedDescription, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .cancel))
        present(alert, animated: true)
    }

    @objc private func libraryActions() {
        let menu = UIAlertController(title: "Libreria sticker", message: nil, preferredStyle: .actionSheet)
        menu.addAction(UIAlertAction(title: "Nuovo pacchetto statico", style: .default) { _ in self.createPack(animated: false) })
        menu.addAction(UIAlertAction(title: "Nuovo pacchetto animato", style: .default) { _ in self.createPack(animated: true) })
        menu.addAction(UIAlertAction(title: "Esporta database", style: .default) { _ in
            do {
                let url = try StickerLibrary.shared.exportDatabase()
                let share = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                share.completionWithItemsHandler = { _, _, _, _ in try? FileManager.default.removeItem(at: url) }
                share.popoverPresentationController?.barButtonItem = self.navigationItem.rightBarButtonItem
                self.present(share, animated: true)
            } catch { self.showError(error) }
        })
        menu.addAction(UIAlertAction(title: "Importa database", style: .default) { _ in
            let confirm = UIAlertController(title: "Sostituire la libreria?", message: "Il database importato sostituirà tutti i pacchetti attuali. Esporta prima un backup se vuoi conservarli.", preferredStyle: .alert)
            confirm.addAction(UIAlertAction(title: "Annulla", style: .cancel))
            confirm.addAction(UIAlertAction(title: "Importa", style: .destructive) { _ in
                let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: false)
                picker.delegate = self
                self.present(picker, animated: true)
            })
            self.present(confirm, animated: true)
        })
        menu.addAction(UIAlertAction(title: "Annulla", style: .cancel))
        menu.popoverPresentationController?.barButtonItem = navigationItem.rightBarButtonItem
        present(menu, animated: true)
    }

    private func createPack(animated: Bool) {
        let alert = UIAlertController(title: "Nuovo pacchetto", message: animated ? "Sticker animati" : "Sticker statici", preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "Nome pacchetto" }
        alert.addTextField { $0.placeholder = "Autore" }
        alert.addAction(UIAlertAction(title: "Annulla", style: .cancel))
        alert.addAction(UIAlertAction(title: "Crea", style: .default) { _ in
            do {
                let format = UIGraphicsImageRendererFormat(); format.scale = 1
                let tray = UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96), format: format).image { context in
                    UIColor(red: 0, green: 0.5, blue: 1, alpha: 1).setFill()
                    context.fill(CGRect(x: 0, y: 0, width: 96, height: 96))
                }
                guard let png = tray.pngData() else { throw StickerPackError.invalidImage }
                let pack = try StickerPack(identifier: UUID().uuidString, name: (alert.textFields?[0].text ?? "").trimmingCharacters(in: .whitespacesAndNewlines), publisher: (alert.textFields?[1].text ?? "").trimmingCharacters(in: .whitespacesAndNewlines), trayImagePNGData: png, publisherWebsite: nil, privacyPolicyWebsite: nil, licenseAgreementWebsite: nil)
                pack.animated = animated
                try StickerLibrary.shared.save(pack)
                self.fetchStickerPacks()
                self.chooseTrayForNewPack = true
                self.show(stickerPack: pack, animated: true)
            } catch { self.showError(error) }
        })
        present(alert, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        do {
            try StickerLibrary.shared.importDatabase(from: url)
            fetchStickerPacks()
        } catch { showError(error) }
    }

    private func show(stickerPack: StickerPack, animated: Bool) {
        // "stickerPackNotAnimated" still animates the push transition on iOS 8 and earlier.
        let identifier = animated ? "stickerPackAnimated" : "stickerPackNotAnimated"
        performSegue(withIdentifier: identifier, sender: stickerPack)
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if let vc = segue.destination as? StickerPackViewController,
            let stickerPack = sender as? StickerPack {
            vc.title = stickerPack.name
            vc.stickerPack = stickerPack
            vc.suggestTrayImage = chooseTrayForNewPack
            chooseTrayForNewPack = false
            vc.navigationItem.hidesBackButton = false
        }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if let navigationBar = navigationController?.navigationBar {

            let contentInset: UIEdgeInsets = {
                if #available(iOS 11.0, *) {
                    return scrollView.adjustedContentInset
                } else {
                    return scrollView.contentInset
                }
            }()

            if scrollView.contentOffset.y <= -contentInset.top {
                navigationBar.shadowImage = UIImage()
            } else {
                navigationBar.shadowImage = nil
            }
        }
    }

    @objc func addButtonTapped(button: UIButton) {
        let loadingAlert: UIAlertController = UIAlertController(title: "Sending to WhatsApp", message: "\n\n", preferredStyle: .alert)
        loadingAlert.addSpinner()
        present(loadingAlert, animated: true)

        stickerPacks[button.tag].sendToWhatsApp { completed in
            loadingAlert.dismiss(animated: true)
        }
    }
}

// MARK: - UITableViewDelegate

extension AllStickerPacksViewController: UITableViewDelegate {

  func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
      selectedIndex = indexPath

      show(stickerPack: stickerPacks[indexPath.row], animated: true)
  }
}

// MARK: - UITableViewDataSource

extension AllStickerPacksViewController: UITableViewDataSource {

  func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
      return stickerPacks.count
  }

  func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
      return 100
  }

  func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
      guard let cell: StickerPackTableViewCell = tableView.dequeueReusableCell(withIdentifier: "StickerPackCell") as? StickerPackTableViewCell else { return UITableViewCell() }
      cell.stickerPack = stickerPacks[indexPath.row]

      let addButton = UIButton(type: .contactAdd)
      addButton.tag = indexPath.row
      addButton.isEnabled = Interoperability.canSend() && stickerPacks[indexPath.row].stickers.count >= Limits.MinStickersPerPack
      addButton.addTarget(self, action: #selector(addButtonTapped(button:)), for: .touchUpInside)
      cell.accessoryView = addButton

      return cell
  }

  func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
      guard editingStyle == .delete else { return }
      do { try StickerLibrary.shared.delete(stickerPacks[indexPath.row]); fetchStickerPacks() }
      catch { showError(error) }
  }
}

extension AllStickerPacksViewController: UIDocumentPickerDelegate {}
